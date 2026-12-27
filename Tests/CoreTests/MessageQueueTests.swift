import Foundation
@testable import RightShortcutsCore
import Testing

@Suite("Messages")
struct MessageQueueTests {
    private let start = Date(timeIntervalSinceReferenceDate: 0)

    private func note(_ text: String) -> Message { Message(text: text, symbol: "checkmark", isProblem: false) }
    private func problem(_ text: String) -> Message { Message(text: text, symbol: "xmark", isProblem: true) }

    /// `#expect` can't call something that changes a value, so the queue sits in an object.
    private final class Screen {
        private var queue = MessageQueue()
        var current: Message? { queue.current }
        var lastProblem: Message? { queue.lastProblem }

        func add(_ message: Message, at time: Date) -> Bool { queue.add(message, at: time) }
        func repeatLastProblem(at time: Date) -> Bool { queue.repeatLastProblem(at: time) }
        func advance(at time: Date) -> Bool {
            queue.advance(at: time) { Message(text: "\($0) more", symbol: "xmark", isProblem: true) }
        }
    }

    @Test func aNewConfirmationReplacesTheOldOne() {
        let queue = Screen()
        #expect(queue.add(note("one"), at: start))
        #expect(queue.add(note("two"), at: start))
        #expect(queue.current == note("two"))
        #expect(!queue.advance(at: start))
        #expect(queue.current == nil)
    }

    @Test func aProblemIsNeverReplaced() {
        let queue = Screen()
        #expect(queue.add(note("copied"), at: start))
        #expect(queue.add(problem("disk full"), at: start), "takes over from a confirmation at once")
        #expect(!queue.add(note("path copied"), at: start))
        #expect(!queue.add(problem("no permission"), at: start))
        #expect(queue.current == problem("disk full"))
        #expect(queue.advance(at: start))
        #expect(queue.current == problem("no permission"))
        #expect(queue.advance(at: start.addingTimeInterval(2)))
        #expect(queue.current == note("path copied"))
    }

    @Test func aLateConfirmationIsDropped() {
        let queue = Screen()
        _ = queue.add(problem("disk full"), at: start)
        _ = queue.add(note("path copied"), at: start)
        #expect(!queue.advance(at: start.addingTimeInterval(4)))
    }

    @Test func theSameProblemCountsOnce() {
        let queue = Screen()
        for text in ["a", "a", "b", "b"] { _ = queue.add(problem(text), at: start) }
        #expect(queue.advance(at: start))
        #expect(queue.current == problem("b"))
        #expect(!queue.advance(at: start))
    }

    @Test func manyProblemsAreCounted() {
        let queue = Screen()
        var shown: [String] = []
        for text in ["a", "b", "c", "d", "e", "f"] { _ = queue.add(problem(text), at: start) }
        repeat { shown.append(queue.current?.text ?? "") } while queue.advance(at: start)
        #expect(shown == ["a", "b", "c", "d", "2 more"])
    }

    @Test func theLastProblemCanBeSeenOnceMore() {
        let queue = Screen()
        #expect(queue.lastProblem == nil)
        _ = queue.add(problem("disk full"), at: start)
        _ = queue.advance(at: start)
        #expect(queue.lastProblem == problem("disk full"))
        #expect(queue.repeatLastProblem(at: start))
        #expect(queue.current == problem("disk full"))
        #expect(queue.lastProblem == nil)
        #expect(!queue.repeatLastProblem(at: start))
    }

    @Test func longerMessagesStayLonger() {
        #expect(note("Path copied").readingTime == 2.5)
        #expect(problem("Disk full").readingTime == 4)
        #expect(problem(String(repeating: "a", count: 150)).readingTime == 10)
        #expect(problem(String(repeating: "设", count: 75)).readingTime == 10)
        #expect(problem(String(repeating: "설", count: 75)).readingTime == 10)
    }
}
