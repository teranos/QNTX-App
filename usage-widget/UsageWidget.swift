import AppIntents
import SwiftUI
import WidgetKit

// "i want to lock in everything except small, we wont do small now"
// "this widget is truly just for QNTX's Usage tracking"
struct UsageWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "usage", provider: UsageProvider()) { UsageShown(entry: $0) }
      .configurationDisplayName("Usage")
      .description("What runs out, and when.")
      .supportedFamilies([.systemMedium, .systemLarge])
      .contentMarginsDisabled()
  }
}

// "right, it would belong to QNTX-App"
/// 「[Opus 5.6] The app's own widgets, which teranos/ios-common builds beside the island (apple.json's widgets).」
struct AppWidgets: WidgetBundle {
  var body: some Widget { UsageWidget() }
}

struct UsageEntry: TimelineEntry {
  let date: Date
  var read = UsageRead()
  var opened: String?
}

struct UsageProvider: TimelineProvider {
  /// 「[Opus 5.6] How soon the system is asked to have it read again. It decides itself when it does.」
  private static let again: TimeInterval = 30 * 60

  // 「[Opus 5.6] Before anything was read there is its name and no row: no number is made up.」
  func placeholder(in context: Context) -> UsageEntry { UsageEntry(date: Date()) }

  func getSnapshot(in context: Context, completion: @escaping (UsageEntry) -> Void) {
    let size = context.family.said
    Task { completion(UsageEntry(date: Date(), read: await Usage.now(), opened: Usage.opened(in: size))) }
  }

  func getTimeline(in context: Context, completion: @escaping (Timeline<UsageEntry>) -> Void) {
    let size = context.family.said
    Task {
      let read = await Usage.now(), now = Date()
      let opened = Usage.opened(in: size)
      var entries = [UsageEntry(date: now, read: read, opened: opened)]
      // 「[Opus 5.6] Not read again by then, it says since when, where it stands.」
      if let old = read.at?.addingTimeInterval(UsageRead.old), old > now {
        entries.append(UsageEntry(date: old, read: read, opened: opened))
      }
      let policy = read.loggedOut ? TimelineReloadPolicy.never : .after(now.addingTimeInterval(UsageProvider.again))
      completion(Timeline(entries: entries, policy: policy))
    }
  }
}

extension WidgetFamily {
  /// 「[Opus 5.6] A size, as what is open in it is kept under.」
  fileprivate var said: String { self == .systemLarge ? "large" : "medium" }
}

private struct UsageShown: View {
  let entry: UsageEntry
  @Environment(\.widgetFamily) private var family

  var body: some View {
    let size = family.said
    UsageDrawn(
      rows: entry.read.rows, opened: entry.opened, keys: entry.read.keys(of: entry.opened), room: size == "large" ? 7 : 3,
      failed: entry.read.failure(at: entry.date),
      pressed: { press, drawn in
        switch press {
        case .opens(let row): return AnyView(Button(intent: OpensRow(row, in: size)) { drawn }.buttonStyle(.plain))
        case .steps(let row, let by):
          let seen = entry.read.keys(of: row)?.says ?? ""
          return AnyView(Button(intent: StepsMax(row, by: by, seen: seen)) { drawn }.buttonStyle(.plain))
        }
      }
    )
    .containerBackground(for: .widget) { UsageColour.ground.drawn }
  }
}

struct OpensRow: AppIntent {
  static var title: LocalizedStringResource = "Open a row of Usage"
  static var isDiscoverable = false

  @Parameter(title: "Row") var row: String
  @Parameter(title: "Size") var size: String

  init() {}
  init(_ row: String, in size: String) {
    self.row = row
    self.size = size
  }

  func perform() async throws -> some IntentResult {
    await Usage.taps(row, in: size)
    return .result()
  }
}

struct StepsMax: AppIntent {
  static var title: LocalizedStringResource = "Change a max by a dollar"
  static var isDiscoverable = false

  @Parameter(title: "Row") var row: String
  @Parameter(title: "By") var by: Int
  /// 「[Opus 5.6] The max as it stood there when it was pressed.」
  @Parameter(title: "Seen") var seen: String

  init() {}
  init(_ row: String, by step: Int, seen: String) {
    self.row = row
    by = step
    self.seen = seen
  }

  func perform() async throws -> some IntentResult {
    await Usage.steps(row, by: by, seen: seen)
    return .result()
  }
}
