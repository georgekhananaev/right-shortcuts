// Composes the five Mac App Store screenshots for one language: a headline and a second line
// over the pictures that capture.sh took, 2880 × 1800 pixels, no transparency.
//
//   swift scripts/store-screenshots/compose.swift <listing .json> <captures folder> <output folder>
//   e.g. swift scripts/store-screenshots/compose.swift docs/app-store/listing/de-DE.json \
//            build/store-screenshots/captures/de build/store-screenshots/de-DE
//
// The listing file holds the captions ("captions": {"1": {"headline": …, "sub": …}, …}).
// Pictures 1 and 3 show Finder itself. They reuse the English pictures in docs/app-store, which
// were taken by hand, and only get new words. Pictures 2, 4 and 5 show the app in the language.
import AppKit

struct Caption: Decodable {
    let headline: String
    let sub: String
}

struct Listing: Decodable {
    let captions: [String: Caption]
}

let canvas = CGSize(width: 2880, height: 1800)

enum Palette {
    static let darkTop = NSColor(srgbRed: 33 / 255, green: 29 / 255, blue: 59 / 255, alpha: 1)
    static let darkBottom = NSColor(srgbRed: 15 / 255, green: 13 / 255, blue: 29 / 255, alpha: 1)
    static let lightTop = NSColor(srgbRed: 244 / 255, green: 241 / 255, blue: 255 / 255, alpha: 1)
    static let lightBottom = NSColor(srgbRed: 221 / 255, green: 214 / 255, blue: 251 / 255, alpha: 1)
    static let ink = NSColor(srgbRed: 24 / 255, green: 21 / 255, blue: 43 / 255, alpha: 1)
    static let inkSoft = NSColor(srgbRed: 96 / 255, green: 91 / 255, blue: 116 / 255, alpha: 1)
    static let paper = NSColor.white
    static let paperSoft = NSColor(srgbRed: 178 / 255, green: 173 / 255, blue: 200 / 255, alpha: 1)
}

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

/// A text set in the system font, which brings the right letters for every script.
func text(_ string: String, size: CGFloat, weight: NSFont.Weight, color: NSColor,
          alignment: NSTextAlignment) -> NSAttributedString {
    let paragraph = NSMutableParagraphStyle()
    paragraph.alignment = alignment
    paragraph.lineBreakMode = .byWordWrapping
    paragraph.lineHeightMultiple = weight == .bold ? 1.02 : 1.12
    return NSAttributedString(string: string, attributes: [
        .font: NSFont.systemFont(ofSize: size, weight: weight),
        .foregroundColor: color,
        .paragraphStyle: paragraph,
        .kern: weight == .bold ? -size * 0.022 : 0,
    ])
}

func height(of string: NSAttributedString, width: CGFloat) -> CGFloat {
    ceil(string.boundingRect(with: CGSize(width: width, height: 10_000),
                             options: [.usesLineFragmentOrigin, .usesFontLeading]).height)
}

/// The largest size, from `size` downwards, at which the text fits into `lines` lines of `width`.
func fitted(_ string: String, size: CGFloat, weight: NSFont.Weight, color: NSColor, alignment: NSTextAlignment,
            width: CGFloat, lines: Int) -> NSAttributedString {
    var current = size
    while current > size * 0.5 {
        let candidate = text(string, size: current, weight: weight, color: color, alignment: alignment)
        let oneLine = height(of: text("Ag", size: current, weight: weight, color: color, alignment: alignment), width: width)
        if height(of: candidate, width: width) <= oneLine * CGFloat(lines) + 2 { return candidate }
        current -= 2
    }
    return text(string, size: current, weight: weight, color: color, alignment: alignment)
}

func fillBackground(top: NSColor, bottom: NSColor, in rect: CGRect) {
    // The gradient always spans the whole canvas, so a part painted later matches what is beside it.
    NSGraphicsContext.saveGraphicsState()
    NSBezierPath(rect: rect).addClip()
    NSGradient(starting: bottom, ending: top)?.draw(in: CGRect(origin: .zero, size: canvas), angle: 90)
    NSGraphicsContext.restoreGraphicsState()
}

func image(at path: String) -> NSImage {
    guard let image = NSImage(contentsOfFile: path) else { fail("Can't read \(path)") }
    return image
}

/// Draws a window picture `width` pixels wide with its top left corner at `origin` (from the top), with a shadow.
func drawWindow(_ picture: NSImage, origin: CGPoint, width: CGFloat) {
    let scale = width / picture.size.width
    let rect = CGRect(x: origin.x, y: canvas.height - origin.y - picture.size.height * scale,
                      width: width, height: picture.size.height * scale)
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.28)
    shadow.shadowBlurRadius = 70
    shadow.shadowOffset = CGSize(width: 0, height: -28)
    shadow.set()
    picture.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1)
    NSGraphicsContext.restoreGraphicsState()
}

/// Draws `string` in a box given from the top of the canvas.
func draw(_ string: NSAttributedString, x: CGFloat, top: CGFloat, width: CGFloat) {
    let textHeight = height(of: string, width: width)
    string.draw(with: CGRect(x: x, y: canvas.height - top - textHeight, width: width, height: textHeight),
                options: [.usesLineFragmentOrigin, .usesFontLeading])
}

/// Draws into a canvas-sized picture without transparency, as the store requires, and saves it as PNG.
func render(to path: String, _ drawing: () -> Void) {
    guard let context = CGContext(data: nil, width: Int(canvas.width), height: Int(canvas.height), bitsPerComponent: 8,
                                  bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { fail("Can't make a canvas") }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
    drawing()
    NSGraphicsContext.restoreGraphicsState()

    let url = URL(fileURLWithPath: path) as CFURL
    guard let picture = context.makeImage(),
          let destination = CGImageDestinationCreateWithURL(url, "public.png" as CFString, 1, nil) else { fail("Can't write \(path)") }
    CGImageDestinationAddImage(destination, picture, nil)
    if !CGImageDestinationFinalize(destination) { fail("Can't write \(path)") }
}

/// Finder on the right, words on the left: the English picture with its words replaced.
func finderPicture(_ source: String, caption: Caption, to path: String) {
    let original = image(at: source)
    let wordsWidth: CGFloat = 1500
    let box = CGRect(x: 190, y: 0, width: 1230, height: canvas.height)
    render(to: path) {
        original.draw(in: CGRect(origin: .zero, size: canvas))
        fillBackground(top: Palette.darkTop, bottom: Palette.darkBottom, in: CGRect(x: 0, y: 0, width: wordsWidth, height: canvas.height))
        let headline = fitted(caption.headline, size: 118, weight: .bold, color: Palette.paper, alignment: .natural,
                              width: box.width, lines: 3)
        let sub = fitted(caption.sub, size: 52, weight: .regular, color: Palette.paperSoft, alignment: .natural,
                         width: box.width, lines: 3)
        let headlineHeight = height(of: headline, width: box.width)
        let gap: CGFloat = 56
        let top = (canvas.height - headlineHeight - gap - height(of: sub, width: box.width)) / 2
        draw(headline, x: box.minX, top: top, width: box.width)
        draw(sub, x: box.minX, top: top + headlineHeight + gap, width: box.width)
    }
}

/// Words on top, centered, over the light background.
func drawTitle(_ caption: Caption, headlineSize: CGFloat, headlineTop: CGFloat, subTop: CGFloat) {
    let width: CGFloat = 2560
    let x = (canvas.width - width) / 2
    draw(fitted(caption.headline, size: headlineSize, weight: .bold, color: Palette.ink, alignment: .center, width: width, lines: 1),
         x: x, top: headlineTop, width: width)
    draw(fitted(caption.sub, size: 52, weight: .regular, color: Palette.inkSoft, alignment: .center, width: width, lines: 1),
         x: x, top: subTop, width: width)
}

func windowPicture(_ capture: String, caption: Caption, to path: String) {
    let window = image(at: capture)
    render(to: path) {
        fillBackground(top: Palette.lightTop, bottom: Palette.lightBottom, in: CGRect(origin: .zero, size: canvas))
        drawTitle(caption, headlineSize: 104, headlineTop: 104, subTop: 248)
        drawWindow(window, origin: CGPoint(x: 546, y: 367), width: 1788)
    }
}

func lightAndDarkPicture(light: String, dark: String, caption: Caption, to path: String) {
    let lightWindow = image(at: light)
    let darkWindow = image(at: dark)
    render(to: path) {
        fillBackground(top: Palette.lightTop, bottom: Palette.lightBottom, in: CGRect(origin: .zero, size: canvas))
        drawTitle(caption, headlineSize: 112, headlineTop: 124, subTop: 276)
        drawWindow(lightWindow, origin: CGPoint(x: 170, y: 439), width: 1420)
        drawWindow(darkWindow, origin: CGPoint(x: 1290, y: 600), width: 1420)
    }
}

let arguments = CommandLine.arguments
guard arguments.count == 4 else { fail("usage: compose.swift <listing .json> <captures folder> <output folder>") }
let (listingPath, captures, output) = (arguments[1], arguments[2], arguments[3])
// scripts/store-screenshots/<this file>, three levels below the repository's root.
let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
let english = root.appendingPathComponent("docs/app-store").path

guard let data = FileManager.default.contents(atPath: listingPath),
      let listing = try? JSONDecoder().decode(Listing.self, from: data),
      let captions = Optional(listing.captions), (1...5).allSatisfy({ captions[String($0)] != nil }) else {
    fail("\(listingPath) has no five captions")
}
try? FileManager.default.createDirectory(atPath: output, withIntermediateDirectories: true)

finderPicture("\(english)/1-finder-menu.png", caption: captions["1"]!, to: "\(output)/1-finder-menu.png")
windowPicture("\(captures)/menu-light.png", caption: captions["2"]!, to: "\(output)/2-menu-items.png")
finderPicture("\(english)/3-new-file.png", caption: captions["3"]!, to: "\(output)/3-new-file.png")
windowPicture("\(captures)/folders-light.png", caption: captions["4"]!, to: "\(output)/4-folders.png")
lightAndDarkPicture(light: "\(captures)/menu-light.png", dark: "\(captures)/menu-dark.png", caption: captions["5"]!,
                    to: "\(output)/5-light-dark.png")
print("Composed \(output)")
