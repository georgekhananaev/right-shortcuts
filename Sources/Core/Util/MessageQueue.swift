import Foundation

/// A short message for the user: a confirmation, or a problem.
public struct Message: Equatable, Sendable {
    public let text: String
    /// An SF Symbol.
    public let symbol: String
    public let isProblem: Bool

    public init(text: String, symbol: String, isProblem: Bool) {
        self.text = text
        self.symbol = symbol
        self.isProblem = isProblem
    }

    /// How many seconds the message stays: about 15 characters a second, and never less than it takes
    /// to notice it. Chinese, Japanese and Korean characters say more each, so they count twice.
    public var readingTime: TimeInterval {
        let length = text.reduce(0) { $0 + (Self.isWide($1) ? 2 : 1) }
        return max(isProblem ? 4 : 2.5, Double(length) / 15)
    }

    private static func isWide(_ character: Character) -> Bool {
        guard let scalar = character.unicodeScalars.first else { return false }
        // Kana, bopomofo, CJK ideographs with their extensions, and Hangul.
        return [0x1100...0x11FF, 0x3040...0x30FF, 0x3100...0x318F, 0x3400...0x4DBF, 0x4E00...0x9FFF,
                0xAC00...0xD7AF, 0xF900...0xFAFF, 0x20000...0x3FFFF].contains { $0.contains(Int(scalar.value)) }
    }
}

/// Decides which message is on screen and which ones wait. A problem is never replaced or lost.
/// A confirmation gives way to anything newer and isn't worth showing late.
public struct MessageQueue: Sendable {
    /// Problems that wait beyond this many are only counted.
    private static let waitingAtMost = 3
    /// A confirmation that couldn't show for this long is dropped.
    private static let confirmationLifetime: TimeInterval = 3

    public private(set) var current: Message?
    private var problems: [Message] = []
    private var uncounted = 0
    private var confirmation: (message: Message, arrival: Date)?
    /// The latest problem, until the user has looked at it again.
    public private(set) var lastProblem: Message?

    public init() {}

    /// - Returns: Whether `current` changed and has to be shown now.
    public mutating func add(_ message: Message, at now: Date = .now) -> Bool {
        if message.isProblem { lastProblem = message }
        guard let current, current.isProblem else {
            self.current = message
            return true
        }
        if !message.isProblem {
            confirmation = (message, now)
        } else if message != current, !problems.contains(message) {
            if problems.count < Self.waitingAtMost { problems.append(message) } else { uncounted += 1 }
        }
        return false
    }

    /// Moves on once the current message has been read.
    /// - Parameter summary: The message that stands for problems that were only counted.
    /// - Returns: Whether there is another message to show.
    public mutating func advance(at now: Date = .now, summary: (Int) -> Message) -> Bool {
        if !problems.isEmpty {
            current = problems.removeFirst()
        } else if uncounted > 0 {
            current = summary(uncounted)
            uncounted = 0
        } else {
            current = confirmation.flatMap { now.timeIntervalSince($0.arrival) <= Self.confirmationLifetime ? $0.message : nil }
            confirmation = nil
        }
        return current != nil
    }

    /// Shows the latest problem once more.
    /// - Returns: Whether `current` changed and has to be shown now.
    public mutating func repeatLastProblem(at now: Date = .now) -> Bool {
        guard let problem = lastProblem else { return false }
        defer { lastProblem = nil }
        return add(problem, at: now)
    }
}
