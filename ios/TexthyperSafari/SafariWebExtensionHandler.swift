import SafariServices
#if os(iOS)
    import TexthyperKit
#endif

/// The native half of the Safari extension: `browser.runtime.sendNativeMessage`
/// in the extension's JavaScript lands here.
final class SafariWebExtensionHandler: NSObject, NSExtensionRequestHandling {
    func beginRequest(with context: NSExtensionContext) {
        let item = context.inputItems.first as? NSExtensionItem
        let message = item?.userInfo?[SFExtensionMessageKey] as? [String: Any]
        let response = NSExtensionItem()
        response.userInfo = [SFExtensionMessageKey: reply(to: message)]
        context.completeRequest(returningItems: [response])
    }

    private func reply(to message: [String: Any]?) -> [String: Any] {
        #if os(iOS)
            SafariExtensionReply.reply(to: message)
        #else
            // The Mac app has no account of its own; the extension signs in itself.
            [:]
        #endif
    }
}
