import Foundation
import TexthyperKit
import WebKit

/// Serves `texthyper://local/…` inside the reader's web view:
///
///     /reader/reader.js, /reader/reader.css   the shared module, from the app bundle
///     /reader/bridge.js                       the native bridge
///     /fonts/Literata.ttf                     the fonts in the app bundle
///     /articles/<id>/images/<file>            offline images from `ArticleStorage`
final class ReaderSchemeHandler: NSObject, WKURLSchemeHandler {
    static let scheme = "texthyper"

    private let storage: ArticleStorage

    init(storage: ArticleStorage) {
        self.storage = storage
    }

    func webView(_: WKWebView, start task: any WKURLSchemeTask) {
        guard let url = task.request.url else { return }
        let path = url.path()
        let parts = path.split(separator: "/").map(String.init)

        let response: (Data, String)?
        switch parts.first {
        case "reader":
            response = readerAsset(parts.dropFirst().joined(separator: "/"))
        case "fonts" where parts.count == 2:
            response = font(parts[1])
        case "articles" where parts.count == 4 && parts[2] == "images":
            response = storage.imageData(articleID: parts[1], fileName: parts[3]).map { ($0, mimeType(for: parts[3])) }
        default:
            response = nil
        }

        guard let (data, mime) = response else {
            task.didReceive(HTTPURLResponse(url: url, statusCode: 404, httpVersion: "HTTP/1.1", headerFields: nil)!)
            task.didFinish()
            return
        }
        let headers = [
            "Content-Type": mime,
            "Content-Length": String(data.count),
            "Access-Control-Allow-Origin": "*",
            "Cache-Control": "no-cache",
        ]
        task.didReceive(HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: headers)!)
        task.didReceive(data)
        task.didFinish()
    }

    func webView(_: WKWebView, stop _: any WKURLSchemeTask) {}

    private func readerAsset(_ name: String) -> (Data, String)? {
        switch name {
        case "bridge.js":
            return (Data(ReaderPage.bridgeJS.utf8), "text/javascript; charset=utf-8")
        case "reader.js", "reader.css":
            guard let url = Bundle.main.url(forResource: name, withExtension: nil, subdirectory: "reader"),
                  let data = try? Data(contentsOf: url)
            else {
                return nil
            }
            return (data, mimeType(for: name))
        default:
            return nil
        }
    }

    private func font(_ name: String) -> (Data, String)? {
        guard ["Literata.ttf", "Literata-Italic.ttf"].contains(name),
              let url = Bundle.main.url(forResource: name, withExtension: nil),
              let data = try? Data(contentsOf: url, options: .mappedIfSafe)
        else {
            return nil
        }
        return (data, "font/ttf")
    }

    private func mimeType(for fileName: String) -> String {
        switch (fileName as NSString).pathExtension.lowercased() {
        case "js": "text/javascript; charset=utf-8"
        case "css": "text/css; charset=utf-8"
        case "png": "image/png"
        case "jpg", "jpeg": "image/jpeg"
        case "gif": "image/gif"
        case "webp": "image/webp"
        case "avif": "image/avif"
        case "svg": "image/svg+xml"
        case "heic": "image/heic"
        default: "application/octet-stream"
        }
    }
}
