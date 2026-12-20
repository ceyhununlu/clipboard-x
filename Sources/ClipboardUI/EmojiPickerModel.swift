import ClipboardCore
import Combine
import Foundation

/// Selection and filtering state for the emoji tab.
@MainActor
final class EmojiPickerModel: ObservableObject {
    nonisolated static let columns = 8

    @Published var query = "" {
        didSet {
            guard query != oldValue else { return }
            refresh(resettingSelection: true)
        }
    }

    @Published var selectedCategoryID: String? {
        didSet {
            guard selectedCategoryID != oldValue else { return }
            refresh(resettingSelection: true)
        }
    }

    @Published private(set) var visibleEmoji: [String] = []
    @Published private(set) var selectedIndex = 0
    @Published private(set) var searchFocusNonce: UInt = 0

    var categories: [EmojiCategory] { EmojiCatalog.categories }

    var selectedCategory: EmojiCategory? {
        guard let selectedCategoryID else { return nil }
        return categories.first { $0.id == selectedCategoryID }
    }

    var selectedEmoji: String? {
        guard visibleEmoji.indices.contains(selectedIndex) else { return nil }
        return visibleEmoji[selectedIndex]
    }

    var isFiltering: Bool {
        !query.trimmingCharacters(in: .whitespaces).isEmpty
    }

    init() {
        // Assign through the storage path without double-refreshing.
        selectedCategoryID = EmojiCatalog.categories.first?.id
        refresh(resettingSelection: true)
    }

    func reset() {
        query = ""
        selectedCategoryID = categories.first?.id
        searchFocusNonce &+= 1
        refresh(resettingSelection: true)
    }

    func focusSearch() {
        searchFocusNonce &+= 1
    }

    func clearQuery() {
        query = ""
    }

    func appendToQuery(_ text: String) {
        query += text
    }

    func deleteBackwardInQuery() {
        guard !query.isEmpty else { return }
        query.removeLast()
    }

    func moveSelection(by delta: Int) {
        guard !visibleEmoji.isEmpty else { return }
        selectedIndex = clamp(selectedIndex + delta)
    }

    /// Moves the highlight around the grid.
    ///
    /// Left and right walk the emoji in reading order, so the end of one row
    /// continues on the next and every emoji is reachable from the keyboard.
    /// Up and down keep the column; stepping down into a shorter last row lands
    /// on its final emoji, and stepping past the first or last row does nothing.
    func moveSelection(rows rowDelta: Int, columns columnDelta: Int) {
        guard !visibleEmoji.isEmpty else { return }
        let columns = Self.columns
        let lastIndex = visibleEmoji.count - 1
        var index = clamp(selectedIndex + columnDelta)

        if rowDelta != 0 {
            let target = index + rowDelta * columns
            if target < 0 {
                // Already on (or jumping past) the first row: stay in the column.
                index %= columns
            } else if target > lastIndex {
                // Only move if there is a row below; never slide sideways
                // along the last row.
                if index / columns < lastIndex / columns { index = lastIndex }
            } else {
                index = target
            }
        }
        selectedIndex = index
    }

    /// Picks a category chip. A chip only scopes the unfiltered grid, so any
    /// search is cleared first — otherwise the click would appear to do nothing.
    func selectCategory(_ id: String) {
        query = ""
        selectedCategoryID = id
    }

    func select(index: Int) {
        selectedIndex = clamp(index)
    }

    private func refresh(resettingSelection: Bool) {
        // Typing a query searches the whole catalog; clearing restores the chip.
        let scope = isFiltering ? nil : selectedCategory
        visibleEmoji = EmojiCatalog.search(query, in: scope)
        selectedIndex = resettingSelection ? 0 : clamp(selectedIndex)
    }

    private func clamp(_ index: Int) -> Int {
        guard !visibleEmoji.isEmpty else { return 0 }
        return min(max(index, 0), visibleEmoji.count - 1)
    }
}
