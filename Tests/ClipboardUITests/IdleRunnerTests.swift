import Foundation
import Testing

@testable import ClipboardUI

@Suite("IdleRunner")
@MainActor
struct IdleRunnerTests {
    /// Collects scheduled work so a test can run it step by step.
    @MainActor
    private final class ManualScheduler {
        private(set) var delays: [TimeInterval] = []
        private var queue: [@MainActor () -> Void] = []

        func schedule(_ delay: TimeInterval, _ work: @escaping @MainActor () -> Void) {
            delays.append(delay)
            queue.append(work)
        }

        /// Runs the oldest scheduled block. Returns false when nothing is queued.
        @discardableResult
        func runNext() -> Bool {
            guard !queue.isEmpty else { return false }
            queue.removeFirst()()
            return true
        }
    }

    @Test("an idle app runs the action after the grace period, exactly once")
    func runsWhenIdle() {
        let scheduler = ManualScheduler()
        var runs = 0
        let runner = IdleRunner(initialDelay: 5, retryInterval: 20, isIdle: { true }, schedule: scheduler.schedule)

        runner.run(whenIdle: { runs += 1 })
        #expect(runs == 0)
        #expect(scheduler.delays == [5])

        scheduler.runNext()
        #expect(runs == 1)
        #expect(!runner.hasPendingAction)
        #expect(!scheduler.runNext())
    }

    @Test("a busy app keeps waiting and runs the action once it becomes idle")
    func waitsWhileBusy() {
        let scheduler = ManualScheduler()
        var idle = false
        var runs = 0
        let runner = IdleRunner(initialDelay: 5, retryInterval: 20, isIdle: { idle }, schedule: scheduler.schedule)

        runner.run(whenIdle: { runs += 1 })
        scheduler.runNext()
        scheduler.runNext()
        #expect(runs == 0)
        #expect(runner.hasPendingAction)
        #expect(scheduler.delays == [5, 20, 20])

        idle = true
        scheduler.runNext()
        #expect(runs == 1)
        #expect(!scheduler.runNext())
    }

    @Test("a newer action replaces a waiting one without starting a second timer")
    func newerActionReplacesWaitingOne() {
        let scheduler = ManualScheduler()
        var ran: [String] = []
        let runner = IdleRunner(isIdle: { true }, schedule: scheduler.schedule)

        runner.run(whenIdle: { ran.append("first") })
        runner.run(whenIdle: { ran.append("second") })
        #expect(scheduler.delays.count == 1)

        scheduler.runNext()
        #expect(ran == ["second"])
    }

    @Test("after running, a later action is scheduled afresh")
    func canBeReused() {
        let scheduler = ManualScheduler()
        var runs = 0
        let runner = IdleRunner(isIdle: { true }, schedule: scheduler.schedule)

        runner.run(whenIdle: { runs += 1 })
        scheduler.runNext()
        runner.run(whenIdle: { runs += 1 })
        scheduler.runNext()

        #expect(runs == 2)
    }
}
