import Foundation

/// Runs an action as soon as the app is idle, checking again on a timer until
/// then.
///
/// Used to install a downloaded update: relaunching is harmless when nothing
/// is on screen, but must not happen while the popup or Settings is in use.
/// Scheduling is injected so the sequencing can be tested without real delays.
@MainActor
final class IdleRunner {
    typealias Scheduler = @MainActor (_ delay: TimeInterval, _ work: @escaping @MainActor () -> Void) -> Void

    private let isIdle: @MainActor () -> Bool
    private let initialDelay: TimeInterval
    private let retryInterval: TimeInterval
    private let schedule: Scheduler
    private var pending: (@MainActor () -> Void)?

    /// - Parameters:
    ///   - initialDelay: Grace period before the first attempt, so an action
    ///     the user just took (a paste still in flight) can finish.
    ///   - retryInterval: How often to look again while the app is busy.
    init(
        initialDelay: TimeInterval = 5,
        retryInterval: TimeInterval = 20,
        isIdle: @escaping @MainActor () -> Bool,
        schedule: Scheduler? = nil
    ) {
        self.initialDelay = initialDelay
        self.retryInterval = retryInterval
        self.isIdle = isIdle
        self.schedule = schedule ?? { delay, work in
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                MainActor.assumeIsolated { work() }
            }
        }
    }

    var hasPendingAction: Bool { pending != nil }

    /// Queues `action`. A newer action replaces one still waiting; the action
    /// runs exactly once.
    func run(whenIdle action: @escaping @MainActor () -> Void) {
        let alreadyWaiting = pending != nil
        pending = action
        if !alreadyWaiting {
            schedule(initialDelay) { [weak self] in self?.attempt() }
        }
    }

    private func attempt() {
        guard let action = pending else { return }
        guard isIdle() else {
            schedule(retryInterval) { [weak self] in self?.attempt() }
            return
        }
        pending = nil
        action()
    }
}
