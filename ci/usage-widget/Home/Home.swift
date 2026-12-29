import XCTest

private struct NotThere: Error { let what: String }

// 「[Opus 5.6] The widget on the Home Screen, tapped as a person does. Each step is a picture in the result bundle, which」
// 「[Opus 5.6] run.sh lays out in seen/.」
final class Home: XCTestCase {
  private let home = XCUIApplication(bundleIdentifier: "com.apple.springboard")

  private func seen(_ name: String) {
    let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    picture.name = name
    picture.lifetime = .keepAlways
    add(picture)
  }

  private func finds(_ words: String, within wait: TimeInterval = 15) throws -> XCUIElement {
    let there = home.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch
    guard there.waitForExistence(timeout: wait) else {
      seen("no " + words)
      print(home.debugDescription)
      throw NotThere(what: words)
    }
    return there
  }

  /// 「[Opus 5.6] A max is pressed once it is seen: what can be found is there before it is drawn, and a tap in between the phone」
  /// 「[Opus 5.6] let go by (its log has every press it took, and not that one).」
  private func steps(_ words: String) throws {
    let there = try finds(words)
    Thread.sleep(forTimeInterval: 3)
    there.tap()
  }

  /// 「[Opus 5.6] Has the node be down, ended (it ends the session), lost (it does a press and says nothing), gone (it says」
  /// 「[Opus 5.6] nothing at all to the widget, and does a press) or up.」
  private func node(is what: String) async throws {
    guard let at = URL(string: "https://localhost:8443/be/" + what) else { throw NotThere(what: what) }
    _ = try await URLSession.shared.data(from: at)
  }

  /// 「[Opus 5.6] The first page: out of an app, iOS goes to the page its icon is on, and from there to the first.」
  private func firstPage() {
    XCUIDevice.shared.press(.home)
    Thread.sleep(forTimeInterval: 2)
    XCUIDevice.shared.press(.home)
    Thread.sleep(forTimeInterval: 1)
  }

  /// 「[Opus 5.6] The phone on GitHub's Mac let a swipe go by once, and stood on its first page (run 52333373640).」
  private func secondPage() throws {
    let page = home.pageIndicators["Page control"]
    for _ in 1...4 {
      home.swipeLeft()
      Thread.sleep(forTimeInterval: 3)
      if (page.value as? String)?.hasPrefix("Page 1 ") != true { return }
    }
    seen("no second page")
    throw NotThere(what: "the second page")
  }

  /// 「[Opus 5.6] The app is opened as a person does, by its icon, and tapped where it stands. Xcode does not have to know that it」
  /// 「[Opus 5.6] came forward: on GitHub's Mac it stood on the screen while Xcode held it to be in the background for a minute,」
  /// 「[Opus 5.6] and failed (run 52412264406).」
  @MainActor
  private func readsAgain() async throws {
    let before = try await asked()
    firstPage()
    let icon = home.icons.matching(NSPredicate(format: "label == %@ AND NOT (value CONTAINS %@)", "Usage run", "Widget")).firstMatch
    guard icon.waitForExistence(timeout: 15) else {
      seen("no icon")
      throw NotThere(what: "the app's icon")
    }
    icon.tap()
    // 「[Opus 5.6] What was drawn less than five seconds ago the widget does not ask the node for again (UsageRead.swift, now).」
    try await Task.sleep(for: .seconds(8))
    seen("the app")
    home.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    try await Task.sleep(for: .seconds(1))
    firstPage()
    // 「[Opus 5.6] The system has it read when it wants to, 20 seconds later once, and what was tapped meanwhile was tapped on」
    // 「[Opus 5.6] other rows (run 52421227289).」
    for _ in 1...60 {
      if try await asked() > before { return try await Task.sleep(for: .seconds(3)) }
      try await Task.sleep(for: .seconds(1))
    }
    seen("not asked again")
    throw NotThere(what: "the widget asking again")
  }

  /// 「[Opus 5.6] How often the widget asked the node for its rows.」
  private func asked() async throws -> Int {
    guard let at = URL(string: "https://localhost:8443/asked") else { throw NotThere(what: "asked") }
    return try JSONDecoder().decode(Int.self, from: try await URLSession.shared.data(from: at).0)
  }

  /// 「[Opus 5.6] An app is launched on the main thread alone.」
  @MainActor
  func testWhatFailedIsSaidWhereItHappened() async throws {
    firstPage()
    _ = try finds("Sentry Spans", within: 60)
    try await node(is: "down")
    try finds("Azure").tap()
    try steps("+$1")
    _ = try finds("it was asked to be")
    seen("7 a press the node did not do")
    try finds("Azure").tap()
    try await readsAgain()
    try finds("the run's node is down", within: 60).tap()
    _ = try finds("it was asked to be")
    seen("8 not read, and why")
    try await node(is: "up")
    try finds("the run's node is down").tap()
    try finds("the run's node is down").tap()
    _ = try finds("Sentry Spans")
    seen("9 read again")
    try await node(is: "ended")
    try await readsAgain()
    _ = try finds("open the app to log in", within: 60)
    seen("10 logged out")
    try await node(is: "up")
  }

  /// 「[Opus 5.6] A press that was done, and whose answer was lost, is not done twice.」
  @MainActor
  func testLostAnswerIsNoSecondStep() async throws {
    try await node(is: "up")
    try await readsAgain()
    _ = try finds("Sentry Spans", within: 60)
    try finds("Azure").tap()
    let shown = try finds("a day").label
    guard let was = shown.split(separator: "$").last.flatMap({ Int($0.prefix { $0.isNumber }) }) else { throw NotThere(what: shown) }
    try await node(is: "lost")
    try steps("+$1")
    _ = try finds("the max here was read after it", within: 30)
    _ = try finds("max $\(was + 1) a day")
    seen("11 a press that was not answered")
    try await node(is: "up")
    try steps("+$1")
    _ = try finds("max $\(was + 2) a day")
    seen("12 the next press")
    try await node(is: "gone")
    try steps("+$1")
    _ = try finds("the max may have changed", within: 30)
    seen("13 not read after it either")
    try await readsAgain()
    _ = try finds("the node did not answer", within: 30)
    _ = try finds("the max may have changed", within: 30)
    seen("13 not read again, and still said")
    try await node(is: "up")
    try steps("+$1")
    _ = try finds("this press was not sent", within: 30)
    _ = try finds("max $\(was + 3) a day")
    seen("14 not sent over one that was done")
    try steps("+$1")
    _ = try finds("max $\(was + 4) a day")
    try finds("Azure").tap()
    _ = try finds("Sentry Spans")
  }

  func testARowOpensAndItsMaxIsStepped() throws {
    firstPage()
    _ = try finds("Sentry Spans", within: 60)
    seen("1 read")
    try finds("Azure").tap()
    _ = try finds("max $1 a day")
    seen("2 opened")
    try steps("+$1")
    _ = try finds("max $2 a day")
    seen("3 stepped")
    try finds("Azure").tap()
    _ = try finds("Sentry Spans")
    Thread.sleep(forTimeInterval: 2)
    seen("4 closed")
    try secondPage()
    _ = try finds("Google")
    seen("5 large")
    try finds("Google").tap()
    _ = try finds("billing account")
    seen("6 not read")
  }
}
