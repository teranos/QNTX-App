import SwiftUI
import WebKit
import WidgetKit

// 「[Opus 5.6] The app as the widget needs it: a page logged in at the node. The rest is the island's own」
// 「[Opus 5.6] (teranos/ios-common island/app): it keeps the page's session where the widget reads it.」
@main
struct RunApp: App {
  // 「[Opus 5.6] The system has a widget read again when it wants to. Tapped, this has it read now.」
  var body: some Scene {
    WindowGroup {
      Page().ignoresSafeArea().overlay {
        Button { WidgetCenter.shared.reloadAllTimelines() } label: {
          Text("read again").frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(Rectangle())
        }
      }
    }
  }
}

private struct Page: UIViewRepresentable {
  func makeUIView(context: Context) -> WKWebView {
    let page = WKWebView()
    if let node = Bundle.main.object(forInfoDictionaryKey: "IslandNode") as? String, let at = URL(string: node) {
      page.load(URLRequest(url: at))
    }
    return page
  }

  func updateUIView(_ page: WKWebView, context: Context) {}
}
