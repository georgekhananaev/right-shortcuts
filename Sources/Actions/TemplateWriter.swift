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
    /// - Parameters:
    ///   - bundledTemplates: The folder holding the templates that ship with the app.
    ///   - region: The region set on the Mac, which decides the paper of a Word document.
    public static func write(_ template: FileTemplate, to destination: URL, bundledTemplates: URL?,
                             region: Locale.Region? = Locale.current.region) throws {
        let manager = FileManager.default
        switch template.source {
        case .text(let content):
            try Data(content.utf8).write(to: destination, options: .withoutOverwriting)
        case .bundled(let resource):
            guard let url = bundledTemplates?.appendingPathComponent(fileName(of: resource, region: region)),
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

    /// Where US Letter is the usual paper, from the Unicode region data. Everywhere else it is A4.
    private static let letterRegions: Set<Locale.Region> = [
        .unitedStates, .canada, .mexico, .belize, .chile, .colombia, .costaRica, .guatemala,
        .nicaragua, .panama, .philippines, .puertoRico, .elSalvador, .venezuela,
    ]

    /// Settings only know "Blank.docx". Which of the two documents that is depends on the region.
    private static func fileName(of resource: String, region: Locale.Region?) -> String {
        guard resource == "Blank.docx", region.map(letterRegions.contains) != true else { return resource }
        return "Blank-A4.docx"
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

    /// A template for a file the user picked. Nothing is copied until `store`.
    public static func draft(from picked: URL) -> FileTemplate {
        let baseName = picked.deletingPathExtension().lastPathComponent
        return FileTemplate(
            name: baseName,
            fileExtension: picked.pathExtension,
            baseName: baseName,
            symbol: "doc.on.doc",
            source: .file(path: picked.path)
        )
    }

    /// Copies the file behind a draft into `directory` and returns the template that uses the copy.
    public static func store(_ draft: FileTemplate, in directory: URL) throws -> FileTemplate {
        guard case .file(let picked) = draft.source else { return draft }
        let manager = FileManager.default
        try manager.createDirectory(at: directory, withIntermediateDirectories: true)
        let stored = directory.appendingPathComponent(FileNaming.fileName(base: draft.id, pathExtension: draft.fileExtension))
        try manager.copyItem(at: URL(fileURLWithPath: picked), to: stored)
        if FileOperations.isLocked(stored) { try setLocked(false, stored) }
        var template = draft
        template.source = .file(path: stored.path)
        return template
    }

    /// Deletes the stored copy of a user template. Files outside `directory` are never touched.
    public static func removeStoredFile(of template: FileTemplate, in directory: URL) {
        guard case .file(let path) = template.source,
              PathMatching.isPath(path, inside: directory.path),
              !PathMatching.isPath(directory.path, inside: path) else { return }
        remove(URL(fileURLWithPath: path))
    }
}
