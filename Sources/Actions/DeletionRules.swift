import Darwin

/// The access rule "everyone deny delete", which macOS puts on Desktop, Documents and the other
/// standard folders. A copy inherits it and could then be neither renamed nor deleted.
enum DeletionRules {
    /// What the rules on the standard folders forbid: deleting them, and tagging Desktop and Documents.
    private static let forbidden = [ACL_DELETE, ACL_WRITE_EXTATTRIBUTES]

    /// True when a rule forbids deleting the item itself. Links are not followed.
    static func forbidDeleting(_ path: String) -> Bool {
        guard let list = acl_get_link_np(path, ACL_TYPE_EXTENDED) else { return false }
        defer { acl_free(UnsafeMutableRawPointer(list)) }
        return denials(in: list).contains { acl_get_perm_np($0.permissions, ACL_DELETE) == 1 }
    }

    /// Lifts the rules that would keep a copy from being renamed, tagged or deleted.
    /// Every other rule on it stays. The item must not be locked.
    static func lift(from path: String) {
        guard let list = acl_get_link_np(path, ACL_TYPE_EXTENDED) else { return }
        defer { acl_free(UnsafeMutableRawPointer(list)) }

        var changed = false
        for (_, permissions) in denials(in: list) {
            for permission in forbidden where acl_get_perm_np(permissions, permission) == 1 {
                acl_delete_perm(permissions, permission)
                changed = true
            }
        }
        guard changed else { return }
        // Removing an entry may move the others, so the list is read again after each one.
        while let emptied = denials(in: list).first(where: { isEmpty($0.entry) }) {
            guard acl_delete_entry(list, emptied.entry) == 0 else { break }
        }
        acl_set_link_np(path, ACL_TYPE_EXTENDED, list)
    }

    /// Takes every rule off an item that is about to be thrown away.
    static func clear(_ path: String) {
        guard let empty = acl_init(1) else { return }
        defer { acl_free(UnsafeMutableRawPointer(empty)) }
        acl_set_link_np(path, ACL_TYPE_EXTENDED, empty)
    }

    /// The "deny" entries of a list. Disks without access lists have none.
    private static func denials(in list: acl_t) -> [(entry: acl_entry_t, permissions: acl_permset_t)] {
        var found: [(entry: acl_entry_t, permissions: acl_permset_t)] = []
        var entry: acl_entry_t?
        var position = ACL_FIRST_ENTRY.rawValue
        while acl_get_entry(list, position, &entry) == 0, let current = entry {
            position = ACL_NEXT_ENTRY.rawValue
            var tag = ACL_UNDEFINED_TAG
            var permissions: acl_permset_t?
            guard acl_get_tag_type(current, &tag) == 0, tag == ACL_EXTENDED_DENY,
                  acl_get_permset(current, &permissions) == 0, let permissions else { continue }
            found.append((current, permissions))
        }
        return found
    }

    private static func isEmpty(_ entry: acl_entry_t) -> Bool {
        var mask: acl_permset_mask_t = 0
        return acl_get_permset_mask_np(entry, &mask) == 0 && mask == 0
    }
}
