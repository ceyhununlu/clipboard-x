import ClipboardCore
import ClipboardPlatform
import Combine
import Foundation

/// Connects the settings UI to the parts of the app that live outside it.
///
/// The window is created lazily and can outlive individual actions, so the
/// composition root fills these in once at launch.
@MainActor
final class SettingsBridge: ObservableObject {
    @Published var hotkeyErrors: [HotkeySlot: String] = [:]
    @Published var loginItemError: String?
    @Published var isLoginItemAvailable = true
    @Published var loginItemStatus = ""
    @Published var storageBytes = 0

    var revealStorage: () -> Void = {}
    var clearHistory: (_ keepingPinned: Bool) -> Void = { _ in }
    var refreshStorage: () -> Void = {}
    var resetSettings: () -> Void = {}
    var quit: () -> Void = {}

    private var storageObservation: AnyCancellable?

    /// Keeps `storageBytes` in step with `store`, so "Disk used" does not sit
    /// at an old figure while Settings stays open and the history changes.
    func follow(_ store: HistoryStore) {
        storageBytes = store.storageBytes
        storageObservation = store.$items
            .dropFirst()
            .sink { [weak self, weak store] _ in
                // Published before the change is complete: the new list lands
                // after this call, and payloads are pruned after that. Measure
                // on the next turn of the run loop.
                Task { @MainActor in
                    guard let self, let store else { return }
                    self.storageBytes = store.storageBytes
                }
            }
    }

    func error(for slot: HotkeySlot) -> String? {
        hotkeyErrors[slot]
    }

    func setError(_ message: String?, for slot: HotkeySlot) {
        // Runs on every settings pass; skip the publish when nothing changed.
        guard hotkeyErrors[slot] != message else { return }
        if let message {
            hotkeyErrors[slot] = message
        } else {
            hotkeyErrors.removeValue(forKey: slot)
        }
    }
}
