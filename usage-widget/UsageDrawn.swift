import SwiftUI

// 「[Opus 5.6] The usage widget as it was locked in on 28 December 2026: https://claude.ai/artifact/YavvH7xEtHsUXV2k3hgmcn.」
// 「[Opus 5.6] ci/usage-draw holds it to those pictures.」
// "the lockscreen will simply be a known limitation"

// "make it friendlier, non urgent, closer together"
// 「[Opus 5.6] The Usage page's colours, each with its counterpart for the widget.」
enum UsageColour: UInt32, CaseIterable {
  case used = 0xd3877d
  case heading = 0xe0b580
  case left = 0x7dba8a
  case usedPaidBefore = 0xb08fc5
  case headingPaidBefore = 0x86aedc
  case light = 0xf9fbff
  case dark = 0x211e1e
  case ground = 0x1a1b1a
  case keys = 0x262826
  case ruled = 0x5b5c5b
  case grey = 0xa9abaa
  case white = 0xffffff

  var drawn: Color { Color(.sRGB, red: part(16), green: part(8), blue: part(0)) }

  fileprivate func part(_ at: UInt32) -> Double { Double((rawValue >> at) & 0xff) / 255 }
}

private enum Law {
  static let one: CGFloat = 32
  static let side: CGFloat = 16
  static let markWide: CGFloat = 18
  static let bar: CGFloat = 16
  static let corner: CGFloat = 3
  static let edge: CGFloat = 5
  static let apart: CGFloat = 8
  static let letter: CGFloat = 7.418
  /// 「[Opus 5.6] Where words stand, from the top of what they are in. An iPhone and a Mac round a text's height each their」
  /// 「[Opus 5.6] own way, and a baseline is the same on both.」
  static let oneStands: CGFloat = 20.5
  static let barStands: CGFloat = 12.75
  static let saysStands: CGFloat = 9.25
  static let keysStand: CGFloat = 27.5
  static let small: CGFloat = 11
  static let between: CGFloat = 2
  static let rule: CGFloat = 0.5
  static let text = Font.system(size: 12, design: .monospaced)
  static let name = Font.system(size: 12, weight: .bold, design: .monospaced)
  static let says = Font.system(size: 9, design: .monospaced)
}

extension View {
  fileprivate func stands(_ baseline: CGFloat) -> some View {
    ZStack(alignment: .topLeading) {
      Color.clear.frame(width: 0, height: 0)
      alignmentGuide(.top) { $0[.firstTextBaseline] - baseline }
    }
  }
}

/// 「[Opus 5.6] One row: what was used of what, where it is heading, and what is said of it once it is tapped.」
struct UsageRow: Hashable {
  /// 「[Opus 5.6] A usage paid for beforehand, as Claude's is, is drawn in colours of its own.」
  enum Kind: Hashable { case spent, paidBefore }

  var name: String
  var used: String
  /// 「[Opus 5.6] The max, and nothing where the line's end says it, as at a percentage.」
  var of: String?
  /// 「[Opus 5.6] Shown once the row is tapped.」
  var says: String
  /// 「[Opus 5.6] Of the whole, from 0 to 1: what was used, and what will have been when it starts over.」
  var share: Double
  var heading: Double
  var kind = Kind.spent
}

/// 「[Opus 5.6] What stands under the row that was tapped: more, the max as it is, and less.」
struct UsageKeys: Hashable {
  var more: String
  var says: String
  var less: String
}

// "i want the usage line to take full width"
/// 「[Opus 5.6] Where everything on a line stands, worked out apart from the drawing.」
struct UsageLine {
  struct Part: Hashable {
    let colour: UsageColour
    let from: CGFloat
    let to: CGFloat
  }

  let parts: [Part]
  let nameInk: UsageColour
  let usedAt: CGFloat
  let usedInk: UsageColour
  let ofAt: CGFloat
  let ofInk: UsageColour

  init(_ row: UsageRow, wide: CGFloat) {
    let share = min(1, max(0, row.share)), heading = min(1, max(share, row.heading))
    let used = (share * wide).rounded(), headed = (heading * wide).rounded()
    let paid = row.kind == .paidBefore
    // 「[Opus 5.6] A part of nothing is not drawn.」
    let parts = [
      Part(colour: paid ? .usedPaidBefore : .used, from: 0, to: used),
      Part(colour: paid ? .headingPaidBefore : .heading, from: used, to: headed),
      Part(colour: .left, from: headed, to: wide),
    ].filter { $0.to > $0.from }
    func ink(_ from: CGFloat, _ to: CGFloat) -> UsageColour {
      UsageColour.ink(on: parts.filter { $0.from < to && $0.to > from }.map(\.colour))
    }
    let nameWide = CGFloat(row.name.count) * Law.letter, usedWide = CGFloat(row.used.count) * Law.letter
    // 「[Opus 5.6] The number ends where what was used ends, and stands beside the name where that is too narrow for both.」
    let fits = used >= Law.edge + nameWide + Law.apart + usedWide + Law.edge
    let usedAt = fits ? used - Law.edge - usedWide : Law.edge + nameWide + Law.apart
    self.parts = parts
    self.usedAt = usedAt
    nameInk = ink(Law.edge, Law.edge + nameWide)
    usedInk = ink(usedAt, usedAt + usedWide)
    ofAt = wide - Law.edge - CGFloat(row.of?.count ?? 0) * Law.letter
    ofInk = ink(ofAt, wide - Law.edge)
  }
}

// "make it so there is a minimum contrast between the colors so i dont need to think about it"
extension UsageColour {
  /// 「[Opus 5.6] WCAG's least for text this size. ci/usage-draw refuses a colour neither ink reaches it on.」
  static let least = 4.5

  /// 「[Opus 5.6] Light or dark, whichever is read best on every colour the words touch.」
  static func ink(on grounds: [UsageColour]) -> UsageColour {
    func worst(_ ink: UsageColour) -> Double { grounds.map { ink.contrast(on: $0) }.min() ?? 0 }
    return worst(.light) >= worst(.dark) ? .light : .dark
  }

  func contrast(on other: UsageColour) -> Double {
    (max(luminance, other.luminance) + 0.05) / (min(luminance, other.luminance) + 0.05)
  }

  private var luminance: Double {
    let linear = [part(16), part(8), part(0)].map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
    return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
  }
}

private struct LineDrawn: View {
  let row: UsageRow

  var body: some View {
    GeometryReader { room in
      let line = UsageLine(row, wide: room.size.width)
      ZStack(alignment: .topLeading) {
        HStack(spacing: 0) {
          ForEach(line.parts, id: \.self) { $0.colour.drawn.frame(width: $0.to - $0.from) }
        }
        Text(row.name).font(Law.name).foregroundColor(line.nameInk.drawn).stands(Law.barStands).offset(x: Law.edge)
        Text(row.used).foregroundColor(line.usedInk.drawn).stands(Law.barStands).offset(x: line.usedAt)
        if let of = row.of { Text(of).foregroundColor(line.ofInk.drawn).stands(Law.barStands).offset(x: line.ofAt) }
      }
    }
    .frame(height: Law.bar).clipShape(RoundedRectangle(cornerRadius: Law.corner, style: .circular))
  }
}

private struct RowDrawn: View {
  let row: UsageRow
  let opened: Bool

  var body: some View {
    VStack(alignment: .leading, spacing: Law.between) {
      LineDrawn(row: row)
      if opened {
        Text(row.says).font(Law.says).foregroundColor(UsageColour.grey.drawn).stands(Law.saysStands)
          .frame(height: Law.small, alignment: .top).offset(x: Law.edge)
      }
    }
    .padding(.horizontal, Law.side)
  }
}

private struct KeysDrawn: View {
  let keys: UsageKeys

  var body: some View {
    GeometryReader { room in
      let side = room.size.width / 4
      HStack(spacing: 0) {
        Text(keys.more).stands(Law.keysStand).padding(.trailing, Law.rule).frame(width: side)
          .frame(maxHeight: .infinity, alignment: .top)
          .overlay(alignment: .trailing) { UsageColour.ruled.drawn.frame(width: Law.rule) }
        Text(keys.says).stands(Law.keysStand).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        Text(keys.less).stands(Law.keysStand).padding(.leading, Law.rule).frame(width: side)
          .frame(maxHeight: .infinity, alignment: .top)
          .overlay(alignment: .leading) { UsageColour.ruled.drawn.frame(width: Law.rule) }
      }
    }
    .foregroundColor(UsageColour.white.drawn).background(UsageColour.keys.drawn)
  }
}

// "i want to lock in everything except small, we wont do small now"
// "this widget is truly just for QNTX's Usage tracking"
struct UsageDrawn: View {
  let rows: [UsageRow]
  /// 「[Opus 5.6] The name of the row that was tapped, and its keys where it has a max to set.」
  var opened: String?
  var keys: UsageKeys?
  /// 「[Opus 5.6] How many rows this size has under its name.」
  let room: Int

  private enum Line: Hashable {
    case row(UsageRow)
    case keys(UsageKeys)
  }

  // 「[Opus 5.6] The keys take a row of their own; the rows move up where the one tapped was the last.」
  private var lines: [Line] {
    var all: [Line] = []
    var from = 0
    for row in rows {
      all.append(.row(row))
      if let keys, opened == row.name {
        all.append(.keys(keys))
        from = max(0, all.count - room)
      }
    }
    return Array(all.dropFirst(from).prefix(room))
  }

  var body: some View {
    GeometryReader { space in
      // 「[Opus 5.6] Whole points, so every row is as high as the others.」
      let high = ((space.size.height - Law.one) / CGFloat(room)).rounded(.down)
      VStack(spacing: 0) {
        HStack(alignment: .top, spacing: 0) {
          Text("\u{aa5c}").foregroundColor(UsageColour.heading.drawn).stands(Law.oneStands)
            .frame(width: Law.markWide, alignment: .leading)
          Text("Usage").foregroundColor(UsageColour.white.drawn).stands(Law.oneStands)
          Spacer(minLength: 0)
        }
        .padding(.horizontal, Law.side).frame(height: Law.one, alignment: .top)
        ForEach(lines, id: \.self) { line in
          VStack(spacing: 0) {
            UsageColour.ruled.drawn.frame(height: Law.rule)
            Group {
              switch line {
              case .row(let row): RowDrawn(row: row, opened: opened == row.name)
              case .keys(let keys): KeysDrawn(keys: keys)
              }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
          }
          .frame(height: high)
        }
        Spacer(minLength: 0)
      }
    }
    .font(Law.text).lineLimit(1).background(UsageColour.ground.drawn)
  }
}
