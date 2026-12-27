import AppKit

/// The pictures next to menu items. Finder turns every size inside a picture into data for each
/// menu, about 74 MB for one app icon, so these hold only the two sizes a menu can show.
@MainActor
public final class MenuIcons {
    /// Points per side.
    private static let size = NSSize(width: 16, height: 16)

    private struct AppIcon: Hashable {
        let path: String
        let appearance: NSAppearance.Name
    }

    /// App icons already drawn, so later menus don't draw them again.
    private var apps: [AppIcon: NSImage] = [:]

    public init() {}

    /// Forgets the kept icons, so apps that changed show their new ones.
    public func clear() {
        apps.removeAll()
    }

    public func image(for node: MenuNode) -> NSImage? {
        if let path = node.appPath { return appIcon(path) }
        guard let name = node.symbol,
              let symbol = NSImage(systemSymbolName: name, accessibilityDescription: nil) else { return nil }
        return Self.glyph(symbol)
    }

    private func appIcon(_ path: String) -> NSImage {
        let key = AppIcon(path: path, appearance: Self.appearance.name)
        if let kept = apps[key] { return kept }
        let icon = NSWorkspace.shared.icon(forFile: path)
        let image = Self.draw { icon.draw(in: $0) }
        apps[key] = image
        return image
    }

    /// Finder shows the menu in its own process and drops the template flag that would let a
    /// symbol take the menu's text colour, so symbols stayed dark on a dark menu. They are drawn
    /// in that colour instead. The menu is built anew for every right-click, so a switch between
    /// Light and Dark shows on the next one.
    private static func glyph(_ symbol: NSImage) -> NSImage {
        draw { bounds in
            let scale = min(bounds.width / symbol.size.width, bounds.height / symbol.size.height)
            let width = symbol.size.width * scale
            let height = symbol.size.height * scale
            let frame = NSRect(x: bounds.midX - width / 2, y: bounds.midY - height / 2, width: width, height: height)
            symbol.draw(in: frame)
            NSColor.labelColor.set()
            frame.fill(using: .sourceAtop)
        }
    }

    /// Runs `drawing` for a normal and a Retina screen, in the current appearance.
    private static func draw(_ drawing: (NSRect) -> Void) -> NSImage {
        let image = NSImage(size: size)
        for scale in [1, 2] {
            guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width) * scale,
                                                pixelsHigh: Int(size.height) * scale, bitsPerSample: 8,
                                                samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                                colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { continue }
            // The size in points comes first: it makes the context pick the artwork meant for small icons.
            bitmap.size = size
            guard let context = NSGraphicsContext(bitmapImageRep: bitmap) else { continue }
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = context
            appearance.performAsCurrentDrawingAppearance { drawing(NSRect(origin: .zero, size: size)) }
            NSGraphicsContext.restoreGraphicsState()
            image.addRepresentation(bitmap)
        }
        return image
    }

    private static var appearance: NSAppearance { NSApplication.shared.effectiveAppearance }
}
