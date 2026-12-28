import AppKit
import WebKit

// 「[Opus 5.6] shot <page.html> <out.png> <width> <height>: a drawing locked in, as WebKit draws it, three pixels to a point.」
let said = CommandLine.arguments
let page = URL(fileURLWithPath: said[1]), out = URL(fileURLWithPath: said[2])
let wide = Double(said[3])!, high = Double(said[4])!

final class Shot: NSObject, WKNavigationDelegate {
  func webView(_ web: WKWebView, didFinish navigation: WKNavigation!) {
    let grown = 3 / fine
    web.setFrameSize(NSSize(width: wide * grown, height: high * grown))
    web.evaluateJavaScript(
      "document.body.style.transformOrigin='0 0';document.body.style.transform='scale(\(grown))';document.body.style.width='\(wide)px'"
    ) { _, wrong in
      if let wrong { print("not scaled: \(wrong)"); exit(1) }
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
        let asks = WKSnapshotConfiguration()
        asks.rect = CGRect(x: 0, y: 0, width: wide * grown, height: high * grown)
        web.takeSnapshot(with: asks) { image, wrong in
          guard let image, let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            print("no picture: \(String(describing: wrong))")
            exit(1)
          }
          let png = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])!
          try! png.write(to: out)
          print("\(out.lastPathComponent) \(cg.width)x\(cg.height)")
          exit(0)
        }
      }
    }
  }
}

let app = NSApplication.shared
app.setActivationPolicy(.prohibited)
let shot = Shot()
// 「[Opus 5.6] Drawn at two pixels to a point whatever the screen has: at the one of GitHub's Mac, WebKit rounds half a point up,」
// 「[Opus 5.6] and the drawing measured against is not the one locked in.」
let fine = 2.0
let web = WKWebView(frame: NSRect(x: 0, y: 0, width: wide * 3, height: high * 3))
let window = NSWindow(contentRect: web.frame, styleMask: .borderless, backing: .buffered, defer: false)
window.contentView = web
web.setValue(fine, forKey: "overrideDeviceScaleFactor")
web.navigationDelegate = shot
web.loadFileURL(page, allowingReadAccessTo: page.deletingLastPathComponent())
DispatchQueue.main.asyncAfter(deadline: .now() + 30) { print("nothing drawn in 30 seconds"); exit(1) }
app.run()
