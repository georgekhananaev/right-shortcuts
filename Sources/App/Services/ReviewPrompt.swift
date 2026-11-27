#if !DIRECT_DOWNLOAD
import StoreKit
import SwiftUI

/// Decides when to show the App Store's rating prompt: once the app has proved useful, and at
/// most once per version. Apple also limits how often the prompt really appears.
@MainActor
enum ReviewPrompt {
    /// Actions that finished without an error before the app asks.
    private static let threshold = 20

    private enum Keys {
        static let completedActions = "completedActions"
        static let askedForVersion = "reviewAskedForVersion"
    }

    private static var defaults: UserDefaults { .standard }

    private static var version: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
    }

    static func noteCompletedAction() {
        defaults.set(defaults.integer(forKey: Keys.completedActions) + 1, forKey: Keys.completedActions)
    }

    static var isDue: Bool {
        defaults.integer(forKey: Keys.completedActions) >= threshold
            && defaults.string(forKey: Keys.askedForVersion) != version
    }

    static func markAsked() {
        defaults.set(version, forKey: Keys.askedForVersion)
    }
}

/// Asks for a rating when the settings window comes to the front and the time is right.
/// The prompt never interrupts a click in Finder.
struct ReviewPromptModifier: ViewModifier {
    @Environment(\.requestReview) private var requestReview
    @Environment(\.controlActiveState) private var controlActiveState

    func body(content: Content) -> some View {
        content.onChange(of: controlActiveState, initial: true) { _, state in
            guard state == .key, ReviewPrompt.isDue else { return }
            ReviewPrompt.markAsked()
            requestReview()
        }
    }
}
#endif
