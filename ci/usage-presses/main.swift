import Foundation

// "cant we make it easier on me, in terms of being able to test most testable mechanical things, before its like, live on my phone ??"
//
// 「[Opus 5.6] A press on a max, answered or not, through the widget's own usage-widget/UsageRead.swift. The node, and where」
// 「[Opus 5.6] failures are sent, are stood in for here. Run by run.sh.」
enum Severity { case warn, error }
struct Made { let title: String, why: String }
enum Island {
  static var sent: [String] = []
  @discardableResult
  static func failed(_ title: String, _ why: String, region: String, severity: Severity) -> Made {
    sent.append(title + ": " + why)
    return Made(title: title, why: why)
  }
  @discardableResult
  static func failed(_ title: String, from error: Error, region: String, severity: Severity) -> Made {
    failed(title, error.localizedDescription, region: region, severity: severity)
  }
}

enum Answers { case answers, losesPress, losesAll, doesNothing, ended }
enum WidgetAsks {
  struct NoSession: LocalizedError { var errorDescription: String? { "the node ended the session the app kept" } }
  static var most = 1, does = Answers.answers, posts = 0, gets = 0, thenDoes: Answers?
  static func node(_ path: String, sending: Data? = nil) async throws -> Data {
    let now = does
    if let then = thenDoes { does = then; thenDoes = nil }
    if now == .ended { throw NoSession() }
    if now == .doesNothing { throw URLError(.cannotConnectToHost) }
    if let sending {
      posts += 1
      most += (try JSONSerialization.jsonObject(with: sending) as! [String: Any])["by"] as! Int
      if now == .losesPress || now == .losesAll { throw URLError(.networkConnectionLost) }
    } else {
      gets += 1
      if now == .losesAll { throw URLError(.networkConnectionLost) }
    }
    return Data(#"{"rows":[{"name":"Azure","used":"$0.40","of":"$\#(most)","says":"-","share":0.1,"heading":0.2,"keys":{"more":"+$1","says":"max $\#(most) a day","less":"-$1"}}]}"#.utf8)
  }
}

var wrong = 0
func holds(_ what: String, _ so: Bool) {
  print((so ? "  yes  " : "  NO   ") + what)
  if !so { wrong += 1 }
}
func fresh(_ name: String) async {
  print(name)
  for key in UserDefaults.standard.dictionaryRepresentation().keys where key.hasPrefix("usage.") { UserDefaults.standard.removeObject(forKey: key) }
  WidgetAsks.most = 1
  WidgetAsks.does = .answers
  WidgetAsks.thenDoes = nil
  WidgetAsks.posts = 0
  await Usage.again()
}
func shown() async -> UsageRead {
  UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "usage.drawn")
  return await Usage.now()
}
func says(_ read: UsageRead) -> String { read.keys(of: "Azure")!.says }
func under(_ read: UsageRead) -> String { read.rows[0].why ?? "" }
func press(seen: String? = nil) async {
  let there = await shown()
  await Usage.steps("Azure", by: 1, seen: seen ?? says(there))
}

await fresh("a press that is answered")
await press()
var read = await shown()
holds("the max is $2 and nothing stands under it", says(read) == "max $2 a day" && under(read) == "" && read.failed == nil)

await fresh("two quick presses, both on what was seen first")
async let one: Void = Usage.steps("Azure", by: 1, seen: "max $1 a day")
async let two: Void = Usage.steps("Azure", by: 1, seen: "max $1 a day")
_ = await (one, two)
holds("they are two steps", WidgetAsks.most == 3)

await fresh("done, the answer lost, the max read after it")
WidgetAsks.does = .losesPress
await press()
read = await shown()
holds("the max is the true one, and it is said", says(read) == "max $2 a day" && under(read).contains("the max here was read after it"))
await Usage.again()
read = await shown()
holds("it is still said once the system drew again", under(read).contains("the max here was read after it"))
WidgetAsks.does = .answers
await press()
read = await shown()
holds("the next press is one step, and nothing is said any more", WidgetAsks.most == 3 && under(read) == "")

await fresh("done, the answer lost, and nothing read after it")
WidgetAsks.does = .losesAll
await press()
await Usage.again()
await Usage.again()
read = await shown()
holds("after two more failed reads it is still said that the max may have changed", under(read).contains("the max may have changed"))
holds("the head says the node did not answer", read.failure(at: Date())?.title == "the node did not answer")
await press()
read = await shown()
holds("a press while the node is gone is not sent, and says so", WidgetAsks.posts == 1 && under(read).contains("this press was not sent"))
WidgetAsks.does = .answers
await press(seen: "max $1 a day")
read = await shown()
holds("back again, a press on the old max is not sent, and says so", WidgetAsks.most == 2 && under(read).contains("this press was not sent"))
await press()
holds("the one after it is one step", WidgetAsks.most == 3)

await fresh("the same, with the widget read in between (the review of #72)")
WidgetAsks.does = .losesAll
await press()
WidgetAsks.does = .answers
await Usage.again()
read = await shown()
holds("it is said that the max was read, and no more that it was not", says(read) == "max $2 a day"
  && under(read).contains("the max here was read after it") && !under(read).contains("may have changed"))
await press(seen: "max $1 a day")
holds("a press on the old max is not a second dollar", WidgetAsks.most == 2)

await fresh("never reached the node")
WidgetAsks.does = .doesNothing
await press()
WidgetAsks.does = .answers
await press()
holds("the next press is sent, and is the only step", WidgetAsks.most == 2)

await fresh("the login ends between the press and the read after it")
WidgetAsks.does = .losesPress
WidgetAsks.thenDoes = .ended
await press()
read = await shown()
holds("the head says to log in", read.failure(at: Date())?.title == "open the app to log in" && read.loggedOut)
holds("the row says so too, and that the max may have changed", under(read).contains("open the app to log in") && under(read).contains("the max may have changed"))
WidgetAsks.does = .answers
await press(seen: "max $1 a day")
holds("logged in again, a press on the old max is not a second dollar", WidgetAsks.most == 2)

await fresh("the login had ended before the press")
WidgetAsks.does = .ended
await press()
read = await shown()
holds("nothing was done, and it is said", WidgetAsks.most == 1 && under(read).contains("this press was not done"))

print(wrong == 0 ? "every one holds" : "\(wrong) do not hold")
exit(wrong == 0 ? 0 : 1)
