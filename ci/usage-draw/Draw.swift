import CoreGraphics
import Foundation
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

// "we just need to get it correct in test runs until the pixels line up"
// 「[Opus 5.6] draw <where>: the usage widget as it was locked in, three pixels to a point.」

// 「[Opus 5.6] Made-up amounts, the same as in drawings/: this repository is public. The widget shows what the node says.」
let said = [
  UsageRow(name: "Sentry Spans", used: "3.3M", of: "4M", says: "runs out 3 Mar, back 9 Mar", share: 0.825, heading: 1),
  UsageRow(name: "Sentry Errors", used: "1200", of: "1500", says: "runs out 5 Mar, back 9 Mar", share: 0.8, heading: 1),
  UsageRow(name: "Azure", used: "$0", of: "$2", says: "$1.50 today from credit, $80.00 left", share: 0, heading: 0),
  UsageRow(name: "Claude", used: "60%", says: "90% by Wed 20:00", share: 0.6, heading: 0.9, kind: .paidBefore),
  UsageRow(name: "AWS", used: "$24.00", of: "$30", says: "$27.00 by 1 Mar", share: 0.8, heading: 0.9),
  UsageRow(name: "GitHub", used: "$4.00", of: "$10", says: "until 1 Mar", share: 0.4, heading: 0.4),
  UsageRow(name: "Google", used: "$0.50", of: "$20.00", says: "until 1 Mar", share: 0.025, heading: 0.025),
]

struct NoPicture: Error { let of: String }
struct NotReadable: Error {
  let on: [UsageColour]
  let contrast: Double
}

// "make it so there is a minimum contrast between the colors so i dont need to think about it"
// 「[Opus 5.6] As a line fills, words can come to stand on any of its colours beside each other, so each of those is held to it.」
func readable() throws -> Double {
  let beside: [[UsageColour]] = [
    [.used], [.heading], [.left], [.usedPaidBefore], [.headingPaidBefore],
    [.used, .heading, .left], [.usedPaidBefore, .headingPaidBefore, .left],
  ]
  var pairs = beside.map { grounds in (UsageColour.ink(on: grounds), grounds) }
  pairs += [(.white, [.ground]), (.white, [.keys]), (.grey, [.ground]), (.heading, [.ground])]
  return try pairs.map { ink, grounds in
    let contrast = grounds.map { ink.contrast(on: $0) }.min() ?? 0
    guard contrast >= UsageColour.least else { throw NotReadable(on: grounds, contrast: contrast) }
    return contrast
  }.min() ?? 0
}

@MainActor
func keep(_ view: some View, _ name: String, _ wide: CGFloat, _ high: CGFloat, in folder: URL) throws {
  var made: CGImage?
  let drawer = ImageRenderer(content: view.frame(width: wide, height: high).environment(\.colorScheme, .dark))
  // 「[Opus 5.6] A phone's: what is laid out falls on its pixels, not on whole points.」
  drawer.scale = 3
  drawer.render(rasterizationScale: 3) { size, draw in
    guard let space = CGColorSpace(name: CGColorSpace.sRGB),
      let bitmap = CGContext(
        data: nil, width: Int((size.width * 3).rounded()), height: Int((size.height * 3).rounded()), bitsPerComponent: 8,
        bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return }
    bitmap.scaleBy(x: 3, y: 3)
    draw(bitmap)
    made = bitmap.makeImage()
  }
  let at = folder.appendingPathComponent(name + ".png") as CFURL
  guard let made, let file = CGImageDestinationCreateWithURL(at, UTType.png.identifier as CFString, 1, nil) else {
    throw NoPicture(of: name)
  }
  CGImageDestinationAddImage(file, made, nil)
  guard CGImageDestinationFinalize(file) else { throw NoPicture(of: name) }
}

@main
struct Draw {
  @MainActor
  static func main() throws {
    print(String(format: "the lowest contrast: %.2f to 1, the least is %.1f", try readable(), UsageColour.least))
    let folder = URL(fileURLWithPath: CommandLine.arguments[1])
    let keys = UsageKeys(more: "+$1", says: "max $2 a day", less: "\u{2212}$1")
    try keep(UsageDrawn(rows: said, room: 3), "medium", 364, 170, in: folder)
    try keep(UsageDrawn(rows: said, opened: "Azure", keys: keys, room: 3), "medium-azure", 364, 170, in: folder)
    try keep(UsageDrawn(rows: said, opened: "Sentry Spans", room: 3), "medium-sentry", 364, 170, in: folder)
    try keep(UsageDrawn(rows: said, room: 7), "large", 364, 382, in: folder)
  }
}
