import AppKit
@testable import RightShortcutsCore
import Testing

/// Finder gets every size inside a picture, so a picture with all of an app icon's sizes makes
/// each right-click move about 74 MB.
@MainActor
@Suite("Menu icons")
struct MenuIconsTests {
    private func node(symbol: String? = nil, appPath: String? = nil) -> MenuNode {
        MenuNode(id: "node", title: "Node", symbol: symbol, appPath: appPath, content: .separator)
    }

    @Test func aPictureHoldsOnlyTheTwoSizesAMenuShows() throws {
        let icons = MenuIcons()
        for node in [node(appPath: "/System/Applications/Utilities/Terminal.app"), node(symbol: "doc.on.doc")] {
            let image = try #require(icons.image(for: node))
            #expect(image.size == NSSize(width: 16, height: 16))
            #expect(image.representations.map(\.pixelsWide) == [16, 32])
            #expect(image.representations.map(\.pixelsHigh) == [16, 32])
            #expect(try #require(image.tiffRepresentation).count < 20_000)
            for case let bitmap as NSBitmapImageRep in image.representations {
                let middle = try #require(bitmap.colorAt(x: bitmap.pixelsWide / 2, y: bitmap.pixelsHigh / 2))
                #expect(middle.alphaComponent > 0, "something is drawn at \(bitmap.pixelsWide) pixels")
            }
        }
    }

    @Test func appIconsAreKeptUntilTheSettingsChange() throws {
        let icons = MenuIcons()
        let terminal = node(appPath: "/System/Applications/Utilities/Terminal.app")
        let first = try #require(icons.image(for: terminal))
        #expect(icons.image(for: terminal) === first)
        icons.clear()
        #expect(icons.image(for: terminal) !== first)
    }

    @Test func anItemWithoutASymbolHasNoPicture() {
        #expect(MenuIcons().image(for: node()) == nil)
    }
}
