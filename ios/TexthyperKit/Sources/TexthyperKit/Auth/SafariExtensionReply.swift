import Foundation

/// Answers the Safari extension's native messages. The extension ships inside
/// the app, so `{ "type": "token" }` hands it the app's token and the user
/// signs in once.
public enum SafariExtensionReply {
    public static func reply(to message: [String: Any]?, settings: ServerSettings = ServerSettings()) -> [String: Any] {
        guard message?["type"] as? String == "token",
              settings.mode == .server,
              let token = settings.token
        else { return [:] }
        var reply: [String: Any] = ["token": token, "server": settings.serverURL.absoluteString]
        if let email = settings.accountEmail { reply["email"] = email }
        return reply
    }
}
