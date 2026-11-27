import Foundation
import notify

/// A system-wide signal between the app and its Finder extension. Darwin notifications cross the
/// sandbox boundary and carry no data, so they are safe for a sandboxed extension to use.
public struct DarwinNotification: Sendable {
    /// The app saved the shared settings; the extension reloads them.
    public static let configChanged = DarwinNotification("com.georgekhananaev.RightShortcuts.configChanged")
    /// The app asks whether Finder is running the extension.
    public static let extensionPing = DarwinNotification("com.georgekhananaev.RightShortcuts.extensionPing")
    /// The running extension answers a ping, and announces itself when Finder starts it.
    public static let extensionPong = DarwinNotification("com.georgekhananaev.RightShortcuts.extensionPong")

    public let name: String

    public init(_ name: String) {
        self.name = name
    }

    public func post() {
        notify_post(name)
    }

    /// Calls `handler` on `queue` every time the signal is posted, for the life of the process.
    public func observe(on queue: DispatchQueue = .main, _ handler: @escaping () -> Void) {
        var token: Int32 = 0
        notify_register_dispatch(name, &token, queue) { _ in handler() }
    }
}
