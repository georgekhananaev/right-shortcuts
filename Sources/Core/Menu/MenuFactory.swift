import AppKit

/// Converts resolved menu nodes into an NSMenu that Finder or the app can show.
@MainActor
public enum MenuFactory {
    public struct Result {
        public let menu: NSMenu
        public let actions: [Int: ActionTarget]
    }

    /// Finder copies menu items before showing them and keeps only basic properties such as
    /// the tag, so each clickable item gets a tag that points into `actions`.
    /// - Parameter icons: Nil when the user wants a menu without pictures.
    public static func makeMenu(from nodes: [MenuNode], icons: MenuIcons?, action: Selector) -> Result {
        var actions: [Int: ActionTarget] = [:]
        let menu = build(nodes, icons: icons, action: action, actions: &actions)
        return Result(menu: menu, actions: actions)
    }

    private static func build(
        _ nodes: [MenuNode],
        icons: MenuIcons?,
        action: Selector,
        actions: inout [Int: ActionTarget]
    ) -> NSMenu {
        let menu = NSMenu(title: "")
        for node in nodes {
            switch node.content {
            case .separator:
                menu.addItem(.separator())
            case .action(let target):
                let item = NSMenuItem(title: node.title, action: action, keyEquivalent: "")
                item.tag = actions.count + 1
                actions[item.tag] = target
                if let icons { setImage(icons.image(for: node), on: item) }
                menu.addItem(item)
            case .submenu(let children):
                let item = NSMenuItem(title: node.title, action: nil, keyEquivalent: "")
                item.submenu = build(children, icons: icons, action: action, actions: &actions)
                if let icons { setImage(icons.image(for: node), on: item) }
                menu.addItem(item)
            }
        }
        return menu
    }

    /// macOS 27 leaves pictures out of menus unless an item asks for them. The SDK for macOS 26
    /// doesn't have the property, so it is set by name.
    private static func setImage(_ image: NSImage?, on item: NSMenuItem) {
        item.image = image
        if item.responds(to: NSSelectorFromString("setPreferredImageVisibility:")) {
            item.setValue(1, forKey: "preferredImageVisibility")
        }
    }
}
