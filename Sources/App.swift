import SwiftUI
import UniformTypeIdentifiers
import WebKit

// Shows the site's pages that the build put into site/ (research-aide
// .github/workflows/mobile-apps.yml), served from the app's own scheme so the pages' relative
// links, fetches, localStorage and Content-Security-Policy work as on the web.
let scheme = "app"
let host = "site"

@main
struct LangLogApp: App {
  var body: some Scene {
    WindowGroup {
      SiteView()
    }
  }
}

struct SiteView: UIViewRepresentable {
  func makeCoordinator() -> Coordinator { Coordinator() }

  func makeUIView(context: Context) -> WKWebView {
    let config = WKWebViewConfiguration()
    config.setURLSchemeHandler(SiteSchemeHandler(), forURLScheme: scheme)
    let web = WKWebView(frame: .zero, configuration: config)
    web.navigationDelegate = context.coordinator
    web.allowsBackForwardNavigationGestures = true
    web.load(URLRequest(url: URL(string: "\(scheme)://\(host)/")!))
    return web
  }

  func updateUIView(_ web: WKWebView, context: Context) {}

  // Links to other sites open in the browser, not inside the app.
  final class Coordinator: NSObject, WKNavigationDelegate {
    func webView(
      _ webView: WKWebView,
      decidePolicyFor action: WKNavigationAction,
      decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
    ) {
      guard let url = action.request.url, url.scheme != scheme else {
        decisionHandler(.allow)
        return
      }
      if action.targetFrame?.isMainFrame ?? true {
        UIApplication.shared.open(url)
        decisionHandler(.cancel)
      } else {
        decisionHandler(.allow)
      }
    }
  }
}

// Serves site/<path> from the app bundle, as a static web host does: a folder address gets its
// index.html, and each file its media type.
final class SiteSchemeHandler: NSObject, WKURLSchemeHandler {
  private let root = Bundle.main.resourceURL!.appendingPathComponent("site").standardizedFileURL

  func webView(_ webView: WKWebView, start task: WKURLSchemeTask) {
    guard let url = task.request.url else { return }
    var path = url.path
    if path.isEmpty || path.hasSuffix("/") { path += "index.html" }
    let relative = String(path.drop(while: { $0 == "/" }))
    let file = root.appendingPathComponent(relative).standardizedFileURL
    guard file.path.hasPrefix(root.path + "/"), let data = try? Data(contentsOf: file) else {
      respond(task, url: url, status: 404, type: nil, data: nil)
      return
    }
    let type = UTType(filenameExtension: file.pathExtension)?.preferredMIMEType
    respond(task, url: url, status: 200, type: type ?? "application/octet-stream", data: data)
  }

  func webView(_ webView: WKWebView, stop task: WKURLSchemeTask) {}

  private func respond(
    _ task: WKURLSchemeTask, url: URL, status: Int, type: String?, data: Data?
  ) {
    let headers = type.map { ["Content-Type": $0] }
    let response = HTTPURLResponse(
      url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers)!
    task.didReceive(response)
    if let data { task.didReceive(data) }
    task.didFinish()
  }
}
