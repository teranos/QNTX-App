import CoreGraphics
import Foundation
import ImageIO

// "why not agree to a number"
// "like at least 97%"
// 「[Opus 5.6] measure <agreed/> <seen/> <least percent>: how much of each picture is the one locked in, pixel by pixel.」
// 「[Opus 5.6] A pixel is off where red, green or blue is more than 48 of 255 away, as an approval's is」
// 「[Opus 5.6] (ci/island-draw/measure.swift). The ground is most of a widget and is right by itself, so what is drawn on it」
// 「[Opus 5.6] is measured apart: the pixels that are not the ground in either picture. Off ones are left red in off/.」

struct Picture {
  let wide: Int, high: Int
  var bytes: [UInt8]
  init?(_ path: String) {
    guard let from = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
      let image = CGImageSourceCreateImageAtIndex(from, 0, nil), let space = CGColorSpace(name: CGColorSpace.sRGB)
    else { return nil }
    var into = [UInt8](repeating: 0, count: image.width * image.height * 4)
    guard
      let drawn = CGContext(
        data: &into, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
        space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return nil }
    drawn.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    (wide, high, bytes) = (image.width, image.height, into)
  }
  func far(_ at: Int, _ other: [UInt8]) -> Int { (0..<3).map { abs(Int(bytes[at + $0]) - Int(other[at + $0])) }.max()! }
  func isGround(_ at: Int) -> Bool { zip(bytes[at..<at + 3], [0x1a, 0x1b, 0x1a] as [Int]).allSatisfy { abs(Int($0) - $1) <= 4 } }
}

let given = CommandLine.arguments
guard given.count == 4, let least = Double(given[3]) else { fatalError("measure <agreed/> <seen/> <least percent>") }
var short = false
try FileManager.default.createDirectory(atPath: given[2] + "/off", withIntermediateDirectories: true)
for file in try FileManager.default.contentsOfDirectory(atPath: given[1]).filter({ $0.hasSuffix(".png") }).sorted() {
  guard let agreed = Picture(given[1] + "/" + file), var seen = Picture(given[2] + "/" + file) else {
    print("\(file): one of the two pictures could not be read")
    exit(2)
  }
  guard agreed.wide == seen.wide, agreed.high == seen.high else {
    print("\(file): \(agreed.wide)x\(agreed.high) agreed, \(seen.wide)x\(seen.high) drawn")
    exit(2)
  }
  // 「[Opus 5.6] The system rounds the widget's corners; what is outside them is in neither.」
  let corner = 66
  var all = 0, off = 0, ink = 0, inkOff = 0
  for y in 0..<agreed.high {
    for x in 0..<agreed.wide {
      let cx = min(max(x, corner), agreed.wide - 1 - corner), cy = min(max(y, corner), agreed.high - 1 - corner)
      guard (x - cx) * (x - cx) + (y - cy) * (y - cy) < (corner - 2) * (corner - 2) else { continue }
      let at = (y * agreed.wide + x) * 4
      let differs = agreed.far(at, seen.bytes) > 48, drawn = !agreed.isGround(at) || !seen.isGround(at)
      all += 1
      if drawn { ink += 1 }
      if differs {
        off += 1
        if drawn { inkOff += 1 }
        seen.bytes.replaceSubrange(at..<at + 4, with: [255, 0, 255, 255])
      }
    }
  }
  let same = 100 * Double(all - off) / Double(all), drawnSame = 100 * Double(ink - inkOff) / Double(ink)
  print(
    file.padding(toLength: 20, withPad: " ", startingAt: 0)
      + String(format: "%6.2f%% the one locked in, %6.2f%% of what is drawn on its ground", same, drawnSame))
  if same < least { short = true }
  if let space = CGColorSpace(name: CGColorSpace.sRGB),
    let into = CGContext(
      data: &seen.bytes, width: seen.wide, height: seen.high, bitsPerComponent: 8, bytesPerRow: seen.wide * 4, space: space,
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue), let image = into.makeImage(),
    let out = CGImageDestinationCreateWithURL(URL(fileURLWithPath: given[2] + "/off/" + file) as CFURL, "public.png" as CFString, 1, nil)
  {
    CGImageDestinationAddImage(out, image, nil)
    if !CGImageDestinationFinalize(out) { print("\(file): off/ was not written") }
  }
}
exit(short ? 1 : 0)
