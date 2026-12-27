import Foundation

/// Whether Finder shows the menu, from the two answers the app can get.
public enum ExtensionStatus: Sendable {
    case on
    case off
    /// Switched on, but not running. Only restarting Finder brings it back.
    case notResponding

    /// How long a switched-on extension may stay silent. It needs a moment after login, after the Mac
    /// wakes up and after Finder restarts.
    public static let patience: TimeInterval = 10

    /// - Parameters:
    ///   - answered: Whether the extension answered the last ping, which it can only do while it runs.
    ///   - finderSaysOn: Finder's own answer. It can stay "off" while the extension runs.
    ///   - silence: How long the extension hasn't answered.
    public init(answered: Bool, finderSaysOn: Bool, silence: TimeInterval) {
        if answered {
            self = .on
        } else if finderSaysOn {
            self = silence < Self.patience ? .on : .notResponding
        } else {
            self = .off
        }
    }
}
