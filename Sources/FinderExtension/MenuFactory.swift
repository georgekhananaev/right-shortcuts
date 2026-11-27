import AppKit
import RightShortcutsCore

/// Converts resolved menu nodes into an NSMenu that Finder can show.
@MainActor
enum MenuFactory {
    struct Result {
        let menu: NSMenu
        let actions: [Int: ActionTarget]
    }

    /// Finder copies menu items before showing them and keeps only basic properties such as
    /// the tag, so each clickable item gets a tag that points into `actions`.
    static func makeMenu(from nodes: [MenuNode], showIcons: Bool, action: Selector) -> Result {
        var actions: [Int: ActionTarget] = [:]
        let menu = build(nodes, showIcons: showIcons, action: action, actions: &actions)
        return Result(menu: menu, actions: actions)
    }

    private static func build(
        _ nodes: [MenuNode],
        showIcons: Bool,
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
                if showIcons { item.image = icon(for: node) }
                menu.addItem(item)
            case .submenu(let children):
                let item = NSMenuItem(title: node.title, action: nil, keyEquivalent: "")
                item.submenu = build(children, showIcons: showIcons, action: action, actions: &actions)
                if showIcons { item.image = icon(for: node) }
                menu.addItem(item)
            }
        }
        return menu
    }

    /// Points per side of a menu icon.
    private static let iconSide: CGFloat = 16

    private static func icon(for node: MenuNode) -> NSImage? {
        if let appPath = node.appPath {
            let image = NSWorkspace.shared.icon(forFile: appPath)
            image.size = NSSize(width: iconSide, height: iconSide)
            return image
        }
        guard let name = node.symbol,
              let symbol = NSImage(systemSymbolName: name, accessibilityDescription: nil) else { return nil }
        return glyph(symbol, color: menuTextColor())
    }

    /// The menu's text colour in the current appearance, as a fixed colour. The menu is built
    /// anew for every right-click, so a switch between Light and Dark shows on the next one.
    private static func menuTextColor() -> NSColor {
        var color = NSColor.labelColor
        NSApplication.shared.effectiveAppearance.performAsCurrentDrawingAppearance {
            color = NSColor.labelColor.usingColorSpace(.sRGB) ?? color
        }
        return color
    }

    /// Finder shows the menu in its own process and drops the template flag that would let a
    /// symbol take the menu's text colour, so symbols stayed dark on a dark menu. Each symbol is
    /// drawn here instead, in `color`, into plain bitmaps (1x and 2x) that Finder shows as they are.
    private static func glyph(_ symbol: NSImage, color: NSColor) -> NSImage {
        let side = iconSide
        let scale = min(side / symbol.size.width, side / symbol.size.height)
        let size = NSSize(width: symbol.size.width * scale, height: symbol.size.height * scale)
        let frame = NSRect(x: (side - size.width) / 2, y: (side - size.height) / 2, width: size.width, height: size.height)

        let image = NSImage(size: NSSize(width: side, height: side))
        for pixelsPerPoint in [1, 2] as [CGFloat] {
            let pixels = Int(side * pixelsPerPoint)
            guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                                                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                                colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
                  let context = NSGraphicsContext(bitmapImageRep: bitmap) else { continue }
            let target = NSRect(x: frame.minX * pixelsPerPoint, y: frame.minY * pixelsPerPoint,
                                width: frame.width * pixelsPerPoint, height: frame.height * pixelsPerPoint)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = context
            symbol.draw(in: target)
            color.set()
            target.fill(using: .sourceAtop)
            NSGraphicsContext.restoreGraphicsState()
            bitmap.size = image.size
            image.addRepresentation(bitmap)
        }
        return image
    }
}
