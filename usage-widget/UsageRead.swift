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
  /// 「[Opus 5.6] The row whose max was not changed: why stands under it, where it was pressed.」
  var pressed: String?
  /// 「[Opus 5.6] The app keeps no session: the widget is not drawn anew until the app has it drawn.」
  var loggedOut = false

  /// 「[Opus 5.6] How long what was said stands before the head says since when.」
  static let old: TimeInterval = 2 * 3600

  var rows: [UsageRow] {
    (said?.rows ?? []).map { row in
      var drawn = row.drawn
      if let failed, pressed == row.name { drawn.why = failed.title + "\n" + failed.why }
      return drawn
    }
  }

  func keys(of name: String?) -> UsageKeys? {
    said?.rows.first { $0.name == name }?.keys.map { UsageKeys(more: $0.more, says: $0.says, less: $0.less ?? "") }
  }

  /// 「[Opus 5.6] What the head says at a time: what failed, or that nothing was read for long.」
  func failure(at now: Date) -> UsageFailure? {
    if let failed, pressed == nil { return failed }
    guard let at, now.timeIntervalSince(at) >= UsageRead.old else { return nil }
    let since = DateFormatter()
    since.locale = Locale(identifier: "en_GB")
    since.dateFormat = "d MMM HH:mm"
    return UsageFailure(
      title: "not read since " + since.string(from: at), why: "The system did not have the widget read since. A tap here does.")
  }
}

enum Usage {
  static let path = "/api/usage/widget"
  private static let keptAs = "usage.read", openedAs = "usage.opened.", drawnAs = "usage.drawn"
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

  /// 「[Opus 5.6] A dollar more or less of a row's max. The node answers the rows as they are then.」
  static func steps(_ row: String, by step: Int) async {
    _ = await read(of: row) {
      try await WidgetAsks.node(asked, sending: try JSONSerialization.data(withJSONObject: ["row": row, "by": step]))
    }
  }

  private static func read(of pressed: String? = nil, _ asks: () async throws -> Data) async -> UsageRead {
    var read = kept()
    do {
      let said = try JSONDecoder().decode(UsageSaid.self, from: try await asks())
      read = UsageRead(said: said, at: Date())
    } catch {
      read.loggedOut = error is WidgetAsks.NoSession
      read.failed = failure(error, before: read.failed)
      read.pressed = pressed
    }
    do {
      held.set(try JSONEncoder().encode(read), forKey: keptAs)
    } catch {
      Island.failed("the usage read was not kept", from: error, region: "usage", severity: .warn)
    }
    held.set(Date().timeIntervalSince1970, forKey: drawnAs)
    return read
  }

  /// 「[Opus 5.6] What is shown of a failure. One that lasts, for the same reason, is the Error that was sent already.」
  private static func failure(_ error: Error, before: UsageFailure?) -> UsageFailure {
    let title: String
    switch error {
    case is WidgetAsks.NoSession: title = "open the app to log in"
    case is URLError: title = "the node was not reached"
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
