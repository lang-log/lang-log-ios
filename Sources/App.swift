import Compression
import CryptoKit
import SwiftUI
import UniformTypeIdentifiers
import WebKit

// Shows the site's pages that the build put into site/site.pack (research-aide
// .github/workflows/mobile-apps.yml), served from the app's own scheme so the pages' relative
// links, fetches, localStorage and Content-Security-Policy work as on the web.
let scheme = "app"
let host = "site"
let packURL = Bundle.main.resourceURL!.appendingPathComponent("site/site.pack")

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

// Serves the site's files from the pack, as a static web host does: a folder address gets its
// index.html, and each file its media type.
final class SiteSchemeHandler: NSObject, WKURLSchemeHandler {
  private let pack = SitePack(url: packURL)

  func webView(_ webView: WKWebView, start task: WKURLSchemeTask) {
    guard let url = task.request.url else { return }
    var path = url.path
    if path.isEmpty || path.hasSuffix("/") { path += "index.html" }
    let relative = String(path.drop(while: { $0 == "/" }))
    guard let data = pack.file(relative) else {
      respond(task, url: url, status: 404, type: nil, data: nil)
      return
    }
    let type = UTType(filenameExtension: (relative as NSString).pathExtension)?.preferredMIMEType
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

// Reads the site's files from site.pack, the one file the build writes the whole site into
// (its format is in research-aide tools/mobile_app.py; the sizes below repeat it there).
// The pack is mapped into memory, not read, so only the files a page asks for are loaded.
final class SitePack {
  private static let magic = Data("SITEPAK1".utf8)
  private static let keyBytes = 8
  private static let offsetBytes = 8
  private static let lengthBytes = 4
  private static let headerBytes = 8 + 4
  private static let entryBytes = keyBytes + offsetBytes + lengthBytes + lengthBytes

  private let data: Data
  private let count: Int

  init(url: URL) {
    let data = try! Data(contentsOf: url, options: .alwaysMapped)
    precondition(data.prefix(Self.magic.count) == Self.magic, "not a site pack")
    self.data = data
    count = Int(bigEndian(data, at: Self.magic.count, bytes: Self.lengthBytes))
  }

  // The file at `path` (relative to the site root, such as "family/index.html"), or nil.
  func file(_ path: String) -> Data? {
    let digest = SHA256.hash(data: Data(path.utf8))
    let key = bigEndian(Data(digest), at: 0, bytes: Self.keyBytes)
    var low = 0
    var high = count - 1
    while low <= high {
      let middle = (low + high) / 2
      let at = Self.headerBytes + middle * Self.entryBytes
      let found = bigEndian(data, at: at, bytes: Self.keyBytes)
      if found < key {
        low = middle + 1
      } else if found > key {
        high = middle - 1
      } else {
        return entry(at: at)
      }
    }
    return nil
  }

  private func entry(at: Int) -> Data? {
    let offsetAt = at + Self.keyBytes
    let storedAt = offsetAt + Self.offsetBytes
    let sizeAt = storedAt + Self.lengthBytes
    let offset = Int(bigEndian(data, at: offsetAt, bytes: Self.offsetBytes))
    let stored = Int(bigEndian(data, at: storedAt, bytes: Self.lengthBytes))
    let size = Int(bigEndian(data, at: sizeAt, bytes: Self.lengthBytes))
    if size == 0 { return Data() }
    let input = data.subdata(in: offset..<offset + stored)
    var output = [UInt8](repeating: 0, count: size)
    // COMPRESSION_ZLIB is raw DEFLATE (RFC 1951), as the pack stores it.
    let written = input.withUnsafeBytes { source in
      let from = source.bindMemory(to: UInt8.self).baseAddress!
      return compression_decode_buffer(&output, size, from, stored, nil, COMPRESSION_ZLIB)
    }
    return written == size ? Data(output) : nil
  }
}

// The big-endian unsigned number of `bytes` bytes at `at` in `data`.
private func bigEndian(_ data: Data, at: Int, bytes: Int) -> UInt64 {
  let start = data.startIndex + at
  return data[start..<start + bytes].reduce(UInt64(0)) { $0 << 8 | UInt64($1) }
}
