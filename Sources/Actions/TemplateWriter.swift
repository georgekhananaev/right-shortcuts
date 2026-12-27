import Darwin
import Foundation
import RightShortcutsCore

/// Creates new files from templates and stores the templates the user adds.
public enum TemplateWriter {
    public enum Failure: LocalizedError, Equatable {
        case missingResource(String)

        public var errorDescription: String? {
            switch self {
            case .missingResource(let name): String(localized: "The template file “\(name)” is missing.")
            }
        }
    }

    /// Creates `destination` from the template. Never overwrites an existing file.
    /// - Parameter bundledTemplates: The folder holding the templates that ship with the app.
    public static func write(_ template: FileTemplate, to destination: URL, bundledTemplates: URL?) throws {
        let manager = FileManager.default
        switch template.source {
        case .text(let content):
            try Data(content.utf8).write(to: destination, options: .withoutOverwriting)
        case .bundled(let resource):
            guard let url = bundledTemplates?.appendingPathComponent(resource),
                  manager.fileExists(atPath: url.path) else { throw Failure.missingResource(resource) }
            try manager.copyItem(at: url, to: destination)
        case .file(let path):
            guard manager.fileExists(atPath: path) else {
                throw Failure.missingResource((path as NSString).lastPathComponent)
            }
            try manager.copyItem(at: URL(fileURLWithPath: path), to: destination)
        }
        do {
            try makeNew(destination, isExecutable: template.makesExecutable)
        } catch {
            remove(destination)
            throw error
        }
    }

    /// What a template can carry that says something about the template and not about the new file:
    /// where it was downloaded from, its Finder tags and when it was last opened.
    private static let traces = [
        "com.apple.metadata:kMDItemWhereFroms", "com.apple.metadata:_kMDItemUserTags", "com.apple.lastuseddate#PS",
    ]

    /// Turns a copy of a template into an ordinary new file: unlocked, open to changes by its owner,
    /// without the template's traces, and dated now.
    private static func makeNew(_ url: URL, isExecutable: Bool) throws {
        let manager = FileManager.default
        // The lock first: nothing else can be changed while it is on.
        if FileOperations.isLocked(url) { try setLocked(false, url) }
        let current = try manager.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int ?? 0o644
        let wanted = isExecutable ? 0o755 : current | 0o200
        if wanted != current { try manager.setAttributes([.posixPermissions: wanted], ofItemAtPath: url.path) }
        traces.forEach { removexattr(url.path, $0, XATTR_NOFOLLOW) }
        // A file with an old date is still better than none, on a disk that doesn't take new ones.
        let now = Date()
        try? manager.setAttributes([.creationDate: now, .modificationDate: now], ofItemAtPath: url.path)
    }

    private static func setLocked(_ locked: Bool, _ url: URL) throws {
        var url = url
        var values = URLResourceValues()
        values.isUserImmutable = locked
        try url.setResourceValues(values)
    }

    private static func remove(_ url: URL) {
        do {
            if FileOperations.isLocked(url) { try setLocked(false, url) }
            try FileManager.default.removeItem(at: url)
        } catch {
            Log.app.error("Couldn’t remove a file: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Copies a file the user picked into `directory` and returns a template for it.
    public static func importTemplate(from source: URL, into directory: URL) throws -> FileTemplate {
        let manager = FileManager.default
        try manager.createDirectory(at: directory, withIntermediateDirectories: true)

        let id = UUID().uuidString
        let fileExtension = source.pathExtension
        let stored = directory.appendingPathComponent(FileNaming.fileName(base: id, pathExtension: fileExtension))
        try manager.copyItem(at: source, to: stored)
        if FileOperations.isLocked(stored) { try setLocked(false, stored) }

        let baseName = source.deletingPathExtension().lastPathComponent
        return FileTemplate(
            id: id,
            name: baseName,
            fileExtension: fileExtension,
            baseName: baseName,
            symbol: "doc.on.doc",
            source: .file(path: stored.path)
        )
    }

    /// Deletes the stored copy of a user template. Files outside `directory` are never touched.
    public static func removeStoredFile(of template: FileTemplate, in directory: URL) {
        guard case .file(let path) = template.source,
              PathMatching.isPath(path, inside: directory.path),
              !PathMatching.isPath(directory.path, inside: path) else { return }
        remove(URL(fileURLWithPath: path))
    }
}
