import Foundation
@testable import RightShortcutsCore
import Testing

@Suite("Signals between the app and the extension")
struct DarwinNotificationTests {
    /// The app's "is the extension on?" check relies on a ping reaching an observer and the answer
    /// coming back, so one full round trip is checked here within a single process.
    @Test func aPingIsAnsweredWithAPong() async {
        let ping = DarwinNotification("com.georgekhananaev.RightShortcuts.tests.ping.\(UUID().uuidString)")
        let pong = DarwinNotification("com.georgekhananaev.RightShortcuts.tests.pong.\(UUID().uuidString)")
        let queue = DispatchQueue(label: "DarwinNotificationTests")
        let answered = await withCheckedContinuation { continuation in
            let once = Once()
            ping.observe(on: queue) { pong.post() }
            pong.observe(on: queue) { once.run { continuation.resume(returning: true) } }
            queue.asyncAfter(deadline: .now() + 5) { once.run { continuation.resume(returning: false) } }
            ping.post()
        }
        #expect(answered, "The pong never arrived")
    }

    @Test func everySignalHasItsOwnName() {
        let names = [DarwinNotification.configChanged, .extensionPing, .extensionPong].map(\.name)
        #expect(Set(names).count == names.count)
        #expect(names.allSatisfy { $0.hasPrefix(AppIdentity.hostBundleID + ".") })
    }
}

/// Runs its work only the first time; used only on the test's serial queue.
private final class Once: @unchecked Sendable {
    private var done = false

    func run(_ work: () -> Void) {
        guard !done else { return }
        done = true
        work()
    }
}
