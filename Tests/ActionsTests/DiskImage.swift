import Foundation

/// A small exFAT disk for one test, like a USB stick. It is thrown away when the test ends.
final class DiskImage {
    let folder: URL
    private let image: URL

    init(megabytes: Int = 16, format: String = "ExFAT") throws {
        let base = FileManager.default.temporaryDirectory.resolvingSymlinksInPath()
            .appendingPathComponent("RightShortcutsDisk-\(UUID().uuidString)")
        folder = base.appendingPathExtension("mounted")
        image = base.appendingPathExtension("dmg")
        try Self.hdiutil("create", "-size", "\(megabytes)m", "-fs", format, "-volname", "RSTEST", image.path)
        try Self.hdiutil("attach", "-nobrowse", "-noautoopen", "-mountpoint", folder.path, image.path)
    }

    deinit {
        try? Self.hdiutil("detach", "-force", folder.path)
        try? FileManager.default.removeItem(at: image)
        try? FileManager.default.removeItem(at: folder)
    }

    func path(_ relative: String) -> String {
        folder.appendingPathComponent(relative).path
    }

    private struct Failed: Error {
        let arguments: [String]
    }

    private static func hdiutil(_ arguments: String...) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/hdiutil")
        process.arguments = arguments + ["-quiet"]
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw Failed(arguments: arguments) }
    }
}
