import ClipboardCore
import Foundation
import Testing

@testable import ClipboardUI

@Suite("SettingsBridge")
@MainActor
struct SettingsBridgeTests {
    @Test("disk usage follows the history while it changes")
    func storageFollowsHistory() async throws {
        let store = HistoryStore(index: InMemoryHistoryIndexStore(), blobs: InMemoryBlobStore())
        store.insert(.text("four"))
        let bridge = SettingsBridge()

        bridge.follow(store)
        #expect(bridge.storageBytes == 4)

        // Settings stays open; the user copies something else.
        let added = try #require(store.insert(.text("twelve bytes")))
        try await waitUntil { bridge.storageBytes == 16 }

        store.delete(added.id)
        try await waitUntil { bridge.storageBytes == 4 }
    }
}

/// Polls a main-actor condition, giving Combine and `Task` hops a chance to run.
@MainActor
private func waitUntil(
    timeout: Duration = .seconds(2),
    _ condition: () -> Bool
) async throws {
    let deadline = ContinuousClock.now.advanced(by: timeout)
    while ContinuousClock.now < deadline {
        if condition() { return }
        try await Task.sleep(for: .milliseconds(10))
    }
    Issue.record("Condition was not met before the timeout")
}
