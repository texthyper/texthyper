import SwiftData
import SwiftUI
import TexthyperKit
import UIKit
import UniformTypeIdentifiers

/// Principal class of the share extension. Reads the shared page, saves it and
/// hosts the SwiftUI "Saved" sheet.
final class ShareViewController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        let model = SaveModel(items: extensionContext?.inputItems as? [NSExtensionItem] ?? []) { [weak self] in
            self?.extensionContext?.completeRequest(returningItems: nil)
        } open: { [weak self] url in
            self?.openApp(url)
        }
        let host = UIHostingController(rootView: SavedSheetView(model: model))
        addChild(host)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(host.view)
        host.didMove(toParent: self)
    }

    /// Share extensions have no API for opening their app
    /// (`NSExtensionContext.open` is for widgets), but the application is in
    /// their responder chain.
    private func openApp(_ url: URL) {
        let application = sequence(first: self as UIResponder, next: \.next).lazy.compactMap { $0 as? UIApplication }.first
        let close = { [weak self] in _ = self?.extensionContext?.completeRequest(returningItems: nil) }
        guard let application else { return close() }
        application.open(url) { _ in close() }
    }
}

@MainActor
@Observable
final class SaveModel {
    enum State: Equatable {
        case saving
        case saved(articleID: String, queued: Bool)
        case notSignedIn
        case failed(String)
    }

    private(set) var state: State = .saving
    private(set) var title: String?
    var folderID: String?
    var tags: [String] = []
    var archived = false

    private let items: [NSExtensionItem]
    private let finish: () -> Void
    private let open: (URL) -> Void
    private let settings = ServerSettings()
    private let account = ServerSettings().accountEmail
    private var dismissTask: Task<Void, Never>?

    init(items: [NSExtensionItem], finish: @escaping () -> Void, open: @escaping (URL) -> Void) {
        self.items = items
        self.finish = finish
        self.open = open
        Task { await save() }
    }

    /// The user is organizing the article; don't close under them.
    func userIsInteracting() {
        dismissTask?.cancel()
    }

    func done() {
        dismissTask?.cancel()
        finish()
    }

    /// Opens the saved article in the app.
    func read() {
        guard case let .saved(articleID, _) = state else { return }
        dismissTask?.cancel()
        open(ArticleLink.url(articleID: articleID))
    }

    private func save() async {
        guard settings.isSignedIn else {
            state = .notSignedIn
            return
        }
        guard let page = await SharedPage.load(from: items) else {
            state = .failed("Nothing to save: no link was shared.")
            return
        }
        title = page.title
        let input = SaveArticleInput(url: page.url.absoluteString, html: page.html, title: page.title)
        // The fixture server lives in the app's process, so in that mode the
        // extension always takes the offline path and the app picks it up.
        if settings.mode == .fixtures {
            queueLocally(input)
            scheduleDismiss()
            return
        }
        do {
            let article = try await settings.makeClient().saveArticle(input)
            title = article.title
            handToApp(article)
            state = .saved(articleID: article.id, queued: false)
        } catch let error as APIError where error.isTransient || error == .invalidServerURL {
            queueLocally(input)
        } catch {
            state = .failed(error.localizedDescription)
        }
        scheduleDismiss()
    }

    private func handToApp(_ article: ArticleDTO) {
        // The app may have signed out while the request was running.
        guard settings.isSignedIn, settings.accountEmail == account else { return }
        try? SavedInbox().add(article)
        SavedInbox.notifyApp()
    }

    /// Offline: queue it in the shared store; the app uploads it on its next sync.
    private func queueLocally(_ input: SaveArticleInput) {
        do {
            let context = try ModelContext(Store.sharedContainer())
            let article = try LocalChanges.save(input, in: context)
            state = .saved(articleID: article.id, queued: true)
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    private func scheduleDismiss() {
        guard case .saved = state else { return }
        let delay = ShareSettings.delay
        dismissTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay.seconds ?? 0.4))
            guard !Task.isCancelled else { return }
            self?.finish()
        }
    }

    // MARK: Organizing after the save

    func apply(_ patch: ArticlePatch) async {
        guard case let .saved(articleID, queued) = state else { return }
        if let folderID = patch.folderID { self.folderID = folderID }
        if let tags = patch.tags { self.tags = tags }
        if let archived = patch.archived { self.archived = archived }
        do {
            if queued {
                let context = try ModelContext(Store.sharedContainer())
                if let article = try context.article(id: articleID) {
                    try LocalChanges.patch(article, patch, in: context)
                }
            } else {
                handToApp(try await settings.makeClient().updateArticle(id: articleID, patch))
            }
        } catch {
            state = .failed(error.localizedDescription)
        }
    }
}

/// What the host app handed us: at least a URL; from Safari also the title
/// and the rendered HTML (see ShareExtension.js).
struct SharedPage: Sendable {
    var url: URL
    var title: String?
    var html: String?

    @MainActor
    static func load(from items: [NSExtensionItem]) async -> SharedPage? {
        var url: URL?
        var title: String?
        var html: String?

        for item in items {
            for provider in item.attachments ?? [] {
                if provider.hasItemConformingToTypeIdentifier(UTType.propertyList.identifier),
                   let plist = try? await provider.loadItem(forTypeIdentifier: UTType.propertyList.identifier) as? [String: Any],
                   let results = plist[NSExtensionJavaScriptPreprocessingResultsKey] as? [String: Any]
                {
                    if let s = results["url"] as? String, let u = URL(string: s) { url = u }
                    if let t = results["title"] as? String, !t.isEmpty { title = t }
                    if let h = results["html"] as? String, !h.isEmpty { html = h }
                } else if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier),
                          let loaded = try? await provider.loadItem(forTypeIdentifier: UTType.url.identifier)
                {
                    if let u = loaded as? URL { url = url ?? u } else if let d = loaded as? Data, let u = URL(dataRepresentation: d, relativeTo: nil) { url = url ?? u }
                } else if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier),
                          let text = try? await provider.loadItem(forTypeIdentifier: UTType.plainText.identifier) as? String,
                          let u = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)), u.host() != nil
                {
                    url = url ?? u
                }
            }
            if title == nil, let text = item.attributedContentText?.string, !text.isEmpty, URL(string: text)?.host() == nil {
                title = text
            }
            if title == nil, let text = item.attributedTitle?.string, !text.isEmpty {
                title = text
            }
        }
        guard let url, let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else { return nil }
        return SharedPage(url: url, title: title, html: html)
    }
}
