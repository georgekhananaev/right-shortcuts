import Foundation
import RightShortcutsCore

/// The file system work behind the built-in actions.
public enum FileOperations {
    public enum Failure: LocalizedError, Equatable {
        case intoItself(String)
        case notText(String)
        case tooLarge(String)
        case protected(String)
        case couldNotCopy(name: String, reason: String)
        case couldNotMove(name: String, reason: String)
        case locked(String)
        case replaced(String)
        case replacedLater(String)

        public var errorDescription: String? {
            switch self {
            case .intoItself(let name): String(localized: "“\(name)” can’t be put inside itself.")
            case .notText(let name): String(localized: "“\(name)” isn’t a text file.")
            case .tooLarge(let name): String(localized: "“\(name)” is too large to copy as text.")
            case .protected(let name): String(localized: "“\(name)” is a system folder, a home folder or a drive, so Right Shortcuts leaves it alone.")
            case .couldNotCopy(let name, let reason): String(localized: "“\(name)” couldn’t be copied: \(reason)")
            case .couldNotMove(let name, let reason): String(localized: "“\(name)” couldn’t be moved: \(reason)")
            case .locked(let name): String(localized: "“\(name)” is locked, so nothing was changed. Unlock it in Finder’s Get Info window first.")
            case .replaced(let name): String(localized: "“\(name)” changed while the question was open, so nothing was deleted.")
            case .replacedLater(let name): String(localized: "“\(name)” changed, so it wasn’t deleted. The items before it are already gone.")
            }
        }
    }

    /// Why a low-level file call failed, as a sentence. The common causes are in the user's language;
    /// anything else uses the system's own wording.
    static func reason(for code: Int32) -> String {
        switch code {
        case ENOSPC, EDQUOT: String(localized: "There isn’t enough free space.")
        case EACCES, EPERM: String(localized: "You don’t have permission.")
        case EROFS: String(localized: "This disk can’t be changed.")
        default: String(cString: strerror(code)) + "."
        }
    }

    /// Refuses to touch the startup disk, drive roots, the home folder and its standard folders,
    /// whichever path leads to them: a link, or the system's other name for the same folder.
    public static func ensureUnprotected(_ paths: [String], homeDirectory: String = UserHome.path) throws {
        let home = canonical(homeDirectory)
        if let path = paths.map(canonical).first(where: { PathSafety.isProtected($0, homeDirectory: home) }) {
            throw Failure.protected(FinderName.of(path))
        }
    }

    /// The one true path of an existing item, with links followed.
    private static func canonical(_ path: String) -> String {
        (try? URL(fileURLWithPath: path).resourceValues(forKeys: [.canonicalPathKey]).canonicalPath) ?? path
    }

    /// Refuses when an item, or anything inside it, is locked. Deleting or moving would stop
    /// half-way at the locked item, so it is better not to start.
    static func ensureNothingLocked(_ paths: [String], control: OperationControl) throws {
        for url in paths.map({ URL(fileURLWithPath: $0) }) {
            if isLocked(url) { throw Failure.locked(url.lastPathComponent) }
            let enumerator = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.isUserImmutableKey])
            while let item = enumerator?.nextObject() as? URL {
                try control.checkCancelled()
                if isLocked(item) { throw Failure.locked(item.lastPathComponent) }
            }
        }
    }

    /// Refuses when a rule forbids deleting an item or a folder inside it. Moving to another disk
    /// would copy everything, empty the original and then stop at that folder.
    static func ensureNoRuleForbidsDeleting(_ url: URL, control: OperationControl) throws {
        func check(_ item: URL) throws {
            guard DeletionRules.forbidDeleting(item.path) else { return }
            throw Failure.couldNotMove(name: item.lastPathComponent, reason: reason(for: EACCES))
        }
        try check(url)
        let enumerator = FileManager.default.enumerator(at: url, includingPropertiesForKeys: nil)
        while let item = enumerator?.nextObject() as? URL {
            try control.checkCancelled()
            try check(item)
        }
    }

    /// True for items with the lock Finder shows in Get Info.
    static func isLocked(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isUserImmutableKey]).isUserImmutable) == true
    }

    /// True for real folders. Packages such as apps count as files.
    public static func isFolder(_ path: String) -> Bool {
        let values = try? URL(fileURLWithPath: path).resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
        return values?.isDirectory == true && values?.isPackage != true
    }

    public static func setHidden(_ hidden: Bool, paths: [String], homeDirectory: String = UserHome.path) throws {
        if hidden { try ensureUnprotected(paths, homeDirectory: homeDirectory) }
        for path in paths {
            var url = URL(fileURLWithPath: path)
            var values = URLResourceValues()
            values.isHidden = hidden
            try url.setResourceValues(values)
        }
    }

    /// Adds execute permission wherever read permission is set, like chmod +x.
    /// Symbolic links are resolved, so the permissions read and written belong to the same file.
    public static func makeExecutable(_ paths: [String]) throws {
        let manager = FileManager.default
        for path in paths.map({ URL(fileURLWithPath: $0).resolvingSymlinksInPath().path }) {
            let current = (try manager.attributesOfItem(atPath: path)[.posixPermissions] as? NSNumber)?.intValue ?? 0o644
            let updated = current | ((current & 0o444) >> 2)
            try manager.setAttributes([.posixPermissions: updated], ofItemAtPath: path)
        }
    }

    /// The items a click on Delete works on. An item inside a folder that is also selected goes with it.
    /// - Throws: When one of them is already gone.
    public static func itemsToDelete(_ paths: [String]) throws -> [ItemIdentity] {
        try ExtraDataFile.withoutThem(PathMatching.withoutNested(paths)).map { path in
            guard let item = ItemIdentity(path) else { throw Failure.replaced((path as NSString).lastPathComponent) }
            return item
        }
    }

    /// Deletes right away, skipping the Trash. Stops before the next item once cancelled.
    /// Something else that took the place of one of the items in the meantime is never deleted.
    public static func deletePermanently(
        _ items: [ItemIdentity],
        homeDirectory: String = UserHome.path,
        control: OperationControl = OperationControl()
    ) throws {
        let paths = items.map(\.path)
        try ensureUnprotected(paths, homeDirectory: homeDirectory)
        try ensureNothingLocked(paths, control: control)
        // Looking for locks can take a while, so everything is compared after it.
        if let changed = items.first(where: { !$0.isStillThere }) {
            throw Failure.replaced((changed.path as NSString).lastPathComponent)
        }
        for (index, item) in items.enumerated() {
            try control.checkCancelled()
            guard item.isStillThere else {
                let name = (item.path as NSString).lastPathComponent
                throw index == 0 ? Failure.replaced(name) : Failure.replacedLater(name)
            }
            try FileManager.default.removeItem(atPath: item.path)
        }
    }

    /// Reads text files and joins them with blank lines in between.
    public static func readText(_ paths: [String], limit: Int = 10_000_000) throws -> String {
        try paths.map { path in
            let name = (path as NSString).lastPathComponent
            let size = (try FileManager.default.attributesOfItem(atPath: path)[.size] as? NSNumber)?.intValue ?? 0
            guard size <= limit else { throw Failure.tooLarge(name) }
            let data = try Data(contentsOf: URL(fileURLWithPath: path))
            guard !data.contains(0), let text = String(data: data, encoding: .utf8) else {
                throw Failure.notText(name)
            }
            return text
        }.joined(separator: "\n\n")
    }
}

/// Folders that a cloud service keeps in sync.
public enum CloudFolders {
    /// True for a folder in iCloud Drive or another cloud provider, or anywhere inside one.
    /// Finder doesn't ask extensions for menu items in these folders.
    public static func isSynced(_ path: String) -> Bool {
        var url = URL(fileURLWithPath: path).standardizedFileURL
        if (try? url.resourceValues(forKeys: [.isUbiquitousItemKey]).isUbiquitousItem) == true { return true }
        // Each provider marks the top folder it manages.
        while url.path != "/" {
            if getxattr(url.path, "com.apple.file-provider-domain-id", nil, 0, 0, 0) >= 0 { return true }
            url.deleteLastPathComponent()
        }
        return false
    }
}
