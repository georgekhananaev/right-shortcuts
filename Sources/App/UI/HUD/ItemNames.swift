import Foundation

/// Names items inside a sentence: “a”, “b” and “c”. A long list is cut short and counted.
enum ItemNames {
    private static let shownAtMost = 4

    static func list(_ names: [String]) -> String {
        let shown = names.prefix(shownAtMost).map { String(localized: "“\($0)”") }.formatted(.list(type: .and, width: .narrow))
        let rest = names.count - shownAtMost
        return rest > 0 ? String(localized: "\(shown) and \(rest) more") : shown
    }
}
