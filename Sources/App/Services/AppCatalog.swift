import AppKit
import RightShortcutsCore

/// Finds the well-known apps that are installed on this Mac.
enum AppCatalog {
    /// Known apps that are installed, in catalog order.
    static func installed() -> [OpenWithApp] {
        KnownApps.all.compactMap { app in
            NSWorkspace.shared.urlForApplication(withBundleIdentifier: app.bundleID).map {
                makeApp(at: $0, knownBundleID: app.bundleID)
            }
        }
    }

    /// Terminal plus the first installed code editor, for a fresh install.
    static func defaultApps() -> [OpenWithApp] {
        let installed = installed()
        let terminal = installed.first { KnownApps.isTerminal(bundleID: $0.bundleID) }
        let editor = installed.first { !KnownApps.isTerminal(bundleID: $0.bundleID) && $0.bundleID != "com.apple.TextEdit" }
        return [terminal, editor].compactMap { $0 }
    }

    /// - Parameter knownBundleID: Used when the app's own files can't be read, which happens
    ///   in the sandbox for apps outside the usual places.
    static func makeApp(at url: URL, knownBundleID: String? = nil) -> OpenWithApp {
        OpenWithApp(appPath: url.path, appName: name(at: url) ?? url.deletingPathExtension().lastPathComponent,
                    bundleID: Bundle(url: url)?.bundleIdentifier ?? knownBundleID)
    }

    /// The app with the place and name it has now, or nil if this Mac doesn't have it anymore.
    static func current(_ app: OpenWithApp) -> OpenWithApp? {
        let path = AppLookup.path(of: app, exists: FileManager.default.fileExists) {
            app.bundleID.map { NSWorkspace.shared.urlsForApplications(withBundleIdentifier: $0).map(\.path) } ?? []
        }
        return path.map { AppLookup.updated(app, path: $0, name: name(at: URL(fileURLWithPath: $0))) }
    }

    /// The name from the app's own files, in the language the Mac uses now. Nil if they can't be read.
    private static func name(at url: URL) -> String? {
        let bundle = Bundle(url: url)
        return bundle?.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
            ?? bundle?.object(forInfoDictionaryKey: "CFBundleName") as? String
    }
}
