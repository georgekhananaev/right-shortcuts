import AppKit
import RightShortcutsCore
import SwiftUI

/// Short confirmation messages near the bottom of the screen, like "Path copied".
@MainActor
final class ToastCenter {
    enum Style {
        case success
        case failure
    }

    static let shared = ToastCenter()

    private static let problemSymbol = "exclamationmark.triangle.fill"

    private var panel: NSPanel?
    private var dismissTask: Task<Void, Never>?
    private var queue = MessageQueue()

    /// Whether there was a problem the user hasn't called back yet.
    var hasLastProblem: Bool { queue.lastProblem != nil }

    /// Shows the message, or lets it wait while a problem is on screen.
    func show(_ message: String, symbol: String, style: Style = .success) {
        if queue.add(Message(text: message, symbol: symbol, isProblem: style == .failure)) { showCurrent() }
    }

    func showLastProblem() {
        if queue.repeatLastProblem() { showCurrent() }
    }

    private func showCurrent() {
        guard let message = queue.current else { return }
        let panel = panel ?? makePanel()
        self.panel = panel

        let content = NSHostingView(rootView: ToastView(message: message))
        let size = content.fittingSize
        let effect = NSVisualEffectView(frame: NSRect(origin: .zero, size: size))
        effect.material = .popover
        effect.blendingMode = .behindWindow
        effect.state = .active
        // A pill for one line; longer notices keep softly rounded corners.
        effect.maskImage = .roundedMask(radius: min(size.height / 2, 20))
        content.frame = effect.bounds
        content.autoresizingMask = [.width, .height]
        effect.addSubview(content)
        panel.contentView = effect

        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        if let visible = screen?.visibleFrame {
            panel.setFrame(NSRect(x: visible.midX - size.width / 2, y: visible.minY + 96,
                                  width: size.width, height: size.height), display: true)
        }

        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.16
            panel.animator().alphaValue = 1
        }

        dismissTask?.cancel()
        dismissTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(message.readingTime))
            guard !Task.isCancelled else { return }
            await NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.3
                panel.animator().alphaValue = 0
            }
            // A newer message may have taken the panel over during the fade.
            guard !Task.isCancelled, let self else { return }
            panel.orderOut(nil)
            let hasNext = queue.advance { count in
                Message(text: String(localized: "More problems: \(count)"), symbol: Self.problemSymbol, isProblem: true)
            }
            if hasNext { showCurrent() }
        }
    }

    /// Runs a step the user started from settings and shows what went wrong, if anything.
    /// Closing a picker is not a problem worth reporting.
    func reportingFailure(_ step: () throws -> Void) {
        do {
            try step()
        } catch is CancellationError {
            return
        } catch {
            Log.app.error("A settings change failed: \(error.localizedDescription, privacy: .public)")
            show(error.localizedDescription, symbol: Self.problemSymbol, style: .failure)
        }
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: true)
        panel.isFloatingPanel = true
        panel.level = .statusBar
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        return panel
    }
}

private struct ToastView: View {
    let message: Message

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: message.symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(message.isProblem ? Color.red : Color.brand)
            Text(message.text)
                .font(.system(size: 13, weight: .medium))
                .lineLimit(6)
                .frame(maxWidth: 420, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 11)
    }
}

extension NSImage {
    /// A stretchable rounded rectangle, used to clip visual effect views.
    static func roundedMask(radius: CGFloat) -> NSImage {
        let edge = radius * 2 + 1
        let image = NSImage(size: NSSize(width: edge, height: edge), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        image.resizingMode = .stretch
        return image
    }
}
