import Foundation
import SacredError

// 「[Opus 5.6] What the widget reads: its rows as the node says them (teranos/QNTX server/usage/widget.go), asked in the」
// 「[Opus 5.6] app's session with the app closed (teranos/ios-common island/widget/WidgetAsks.swift).」

/// 「[Opus 5.6] The node's answer, key for key.」
struct UsageSaid: Codable, Hashable {
  struct Row: Codable, Hashable {
    struct Keys: Codable, Hashable {
      var more: String
      var says: String
      var less: String?
    }

    var name: String
    var used: String
    var of: String?
    var says: String
    var share: Double
    var heading: Double
    var paid_before: Bool?
    var keys: Keys?
    var why: String?

    var drawn: UsageRow {
      UsageRow(
        name: name, used: used, of: of, says: says, share: share, heading: heading,
        kind: paid_before == true ? .paidBefore : .spent, why: why)
    }
  }

  var rows: [Row]
}

/// 「[Opus 5.6] What the widget holds between two drawings: what was said last and when, and what failed since.」
struct UsageRead: Codable, Hashable {
  var said: UsageSaid?
  var at: Date?
  var failed: UsageFailure?
  /// 「[Opus 5.6] What became of a press that was not simply done. It stands under its row, where it was pressed, whatever」
  /// 「[Opus 5.6] the head says of the reads after it.」
  struct Press: Codable, Hashable {
    var row: String
    var became: UsageFailure
    var at: Date
    /// 「[Opus 5.6] Why it got no answer, while the max was not read after it either.」
    var unread: UsageFailure?

    /// 「[Opus 5.6] The same, once the max was read.」
    var read: Press {
      guard let unread else { return self }
      return Press(row: row, became: unread.and(Usage.readAfter), at: at)
    }
  }
  var press: Press?
  /// 「[Opus 5.6] The app keeps no session: the widget is not drawn anew until the app has it drawn.」
  var loggedOut = false

  /// 「[Opus 5.6] How long what was said stands before the head says since when.」
  static let old: TimeInterval = 2 * 3600

  var rows: [UsageRow] {
    (said?.rows ?? []).map { row in
      var drawn = row.drawn
      if let press, press.row == row.name { drawn.why = press.became.title + "\n" + press.became.why }
      return drawn
    }
  }

  func keys(of name: String?) -> UsageKeys? {
    said?.rows.first { $0.name == name }?.keys.map { UsageKeys(more: $0.more, says: $0.says, less: $0.less ?? "") }
  }

  /// 「[Opus 5.6] What the head says at a time: what failed, or that nothing was read for long.」
  func failure(at now: Date) -> UsageFailure? {
    if let failed { return failed }
    guard let at, now.timeIntervalSince(at) >= UsageRead.old else { return nil }
    let since = DateFormatter()
    since.locale = Locale(identifier: "en_GB")
    since.dateFormat = "d MMM HH:mm"
    return UsageFailure(
      title: "not read since " + since.string(from: at), why: "The system did not have the widget read since. A tap here does.")
  }
}

extension UsageFailure {
  fileprivate func and(_ became: String) -> UsageFailure { UsageFailure(title: title, why: why + "\n" + became) }
}

/// 「[Opus 5.6] Does one thing after the other, in the order they came: two quick presses are two steps.」
private actor OneByOne {
  private var last: Task<Void, Never>?

  func does(_ what: @escaping @Sendable () async -> Void) async {
    let before = last
    let now = Task {
      await before?.value
      await what()
    }
    last = now
    await now.value
  }
}

enum Usage {
  static let path = "/api/usage/widget"
  private static let keptAs = "usage.read", openedAs = "usage.opened.", drawnAs = "usage.drawn"
  /// 「[Opus 5.6] A press on a row was sent, and nothing the node said since tells whether it was done.」
  private static let unansweredAs = "usage.unanswered."
  private static let presses = OneByOne()
  fileprivate static let readAfter = "the max here was read after it"
  private static var held: UserDefaults { .standard }

  /// 「[Opus 5.6] The node names a time in the phone's own zone.」
  private static var asked: String {
    var zone = CharacterSet.alphanumerics
    zone.insert(charactersIn: "/_-")
    return path + "?zone=" + (TimeZone.current.identifier.addingPercentEncoding(withAllowedCharacters: zone) ?? "UTC")
  }

  // 「[Opus 5.6] The system draws each size by itself, and all of them after a press: what was read or pressed just now is」
  // 「[Opus 5.6] drawn, and the node is not asked again for it. Logged out it is: the app may have a session since.」
  static func now() async -> UsageRead {
    let read = kept()
    if !read.loggedOut, Date().timeIntervalSince1970 - held.double(forKey: drawnAs) < 5 { return read }
    return await again()
  }

  @discardableResult
  static func again() async -> UsageRead { await read { try await WidgetAsks.node(asked) } }

  /// 「[Opus 5.6] A dollar more or less of a row's max, which was seen as it is said here. The node answers the rows as they」
  /// 「[Opus 5.6] are then.」
  static func steps(_ row: String, by step: Int, seen: String) async {
    await presses.does { await sends(row, by: step, seen: seen) }
  }

  // 「[Opus 5.6] A press can be done and its answer be lost: sent again it would be a second dollar. So the max is read after a」
  // 「[Opus 5.6] press that failed, and where that failed too, before the next one is sent. That one is sent only where the max」
  // 「[Opus 5.6] still is what was seen as it was pressed. Kept before it is sent: the system may end this at any time.」
  private static func sends(_ row: String, by step: Int, seen: String) async {
    let unanswered = unansweredAs + row
    if held.bool(forKey: unanswered) {
      let stands = await read { try await WidgetAsks.node(asked) }
      if let failed = stands.failed { return says(failed, "this press was not sent", under: row) }
      held.set(false, forKey: unanswered)
      guard stands.keys(of: row)?.says == seen else {
        let failed = Island.failed(
          "this press was not sent", "the max was changed before it", region: "usage", severity: .warn)
        return says(UsageFailure(title: failed.title, why: failed.why), "it stands here as it is now", under: row)
      }
    }
    held.set(true, forKey: unanswered)
    let pressed = await read {
      try await WidgetAsks.node(asked, sending: try JSONSerialization.data(withJSONObject: ["row": row, "by": step]))
    }
    guard let failed = pressed.failed else {
      held.set(false, forKey: unanswered)
      return tells(nil)
    }
    if pressed.loggedOut {
      held.set(false, forKey: unanswered)
      return says(failed, "this press was not done", under: row)
    }
    let stands = await read { try await WidgetAsks.node(asked) }
    guard let since = stands.failed else {
      held.set(false, forKey: unanswered)
      return says(failed, readAfter, under: row)
    }
    // 「[Opus 5.6] Logged out since, that is what there is to do something about.」
    let shown = (stands.loggedOut ? since : failed).and("the max may have changed: it was not read after the press")
    tells(UsageRead.Press(row: row, became: shown, at: Date(), unread: failed))
  }

  /// 「[Opus 5.6] What became of a press stands under its row, with what failed whole above it.」
  private static func says(_ failed: UsageFailure, _ became: String, under row: String) {
    tells(UsageRead.Press(row: row, became: failed.and(became), at: Date()))
  }

  private static func tells(_ press: UsageRead.Press?) {
    var read = kept()
    read.press = press
    keeps(read)
  }

  /// 「[Opus 5.6] How long what became of a press stands once the max was read: the system draws again by itself, and that is」
  /// 「[Opus 5.6] no reason for it to go before it was seen. Where the max is not read, it stays.」
  private static let seenWithin: TimeInterval = 60

  private static func read(_ asks: () async throws -> Data) async -> UsageRead {
    var read: UsageRead
    do {
      let said = try JSONDecoder().decode(UsageSaid.self, from: try await asks())
      let press = kept().press.flatMap { Date().timeIntervalSince($0.at) < seenWithin ? $0.read : nil }
      read = UsageRead(said: said, at: Date(), press: press)
    } catch {
      read = kept()
      read.loggedOut = error is WidgetAsks.NoSession
      read.failed = failure(error, before: read.failed)
    }
    keeps(read)
    return read
  }

  private static func keeps(_ read: UsageRead) {
    do {
      held.set(try JSONEncoder().encode(read), forKey: keptAs)
    } catch {
      Island.failed("the usage read was not kept", from: error, region: "usage", severity: .warn)
    }
    held.set(Date().timeIntervalSince1970, forKey: drawnAs)
  }

  /// 「[Opus 5.6] What is shown of a failure. One that lasts, for the same reason, is the Error that was sent already.」
  private static func failure(_ error: Error, before: UsageFailure?) -> UsageFailure {
    let title: String
    switch error {
    case is WidgetAsks.NoSession: title = "open the app to log in"
    case is URLError: title = "the node did not answer"
    default: title = "what the node says of usage does not read"
    }
    if let before, before == UsageFailure(title: title, why: error.localizedDescription) { return before }
    let failure = Island.failed(title, from: error, region: "usage", severity: .warn)
    return UsageFailure(title: failure.title, why: failure.why)
  }

  private static func kept() -> UsageRead {
    guard let raw = held.data(forKey: keptAs) else { return UsageRead() }
    do {
      return try JSONDecoder().decode(UsageRead.self, from: raw)
    } catch {
      let failure = Island.failed("the usage kept does not read", from: error, region: "usage", severity: .warn)
      return UsageRead(failed: UsageFailure(title: failure.title, why: failure.why))
    }
  }

  // "instead that piece of text should show, when expanded"
  /// 「[Opus 5.6] Which row is open, in each size by itself. Tapped again it closes.」
  static func opened(in size: String) -> String? { held.string(forKey: openedAs + size) }

  // 「[Opus 5.6] The head is tapped where it says that nothing was read: it is read again then, and where it is not, why」
  // 「[Opus 5.6] stands under it.」
  static func taps(_ row: String, in size: String) async {
    let opens = opened(in: size) != row
    var stands = opens
    if row == UsageDrawn.head, opens { stands = await again().failed != nil }
    held.set(stands ? row : nil, forKey: openedAs + size)
    held.set(Date().timeIntervalSince1970, forKey: drawnAs)
  }
}
