import ClipboardCore
@testable import ClipboardUI
import Foundation
import Testing

@Suite("EmojiPickerModel")
@MainActor
struct EmojiPickerModelTests {
    @Test func filtersByQueryAcrossCategories() {
        let model = EmojiPickerModel()
        // Start on smileys, then search for something outside that chip.
        model.selectedCategoryID = "smileys"
        model.query = "rocket"
        #expect(model.visibleEmoji.contains("🚀"))
        #expect(model.selectedIndex == 0)
    }

    @Test func gridNavigationWrapsWithinBounds() {
        let model = EmojiPickerModel()
        model.selectedCategoryID = "smileys"
        model.moveSelection(rows: 0, columns: 3)
        #expect(model.selectedIndex == 3)
        model.moveSelection(rows: 1, columns: 0)
        #expect(model.selectedIndex == 3 + EmojiPickerModel.columns)
        model.moveSelection(by: 10_000)
        #expect(model.selectedIndex == model.visibleEmoji.count - 1)
    }

    @Test("left and right walk the grid in reading order, across row ends")
    func horizontalMovementContinuesOntoTheNextRow() {
        let model = EmojiPickerModel()
        model.selectedCategoryID = "smileys"
        let lastColumn = EmojiPickerModel.columns - 1

        model.select(index: lastColumn)
        model.moveSelection(rows: 0, columns: 1)
        #expect(model.selectedIndex == lastColumn + 1)

        model.moveSelection(rows: 0, columns: -1)
        #expect(model.selectedIndex == lastColumn)
    }

    @Test("left at the first emoji and right at the last one stay put")
    func horizontalMovementStopsAtTheEnds() {
        let model = EmojiPickerModel()
        model.selectedCategoryID = "smileys"

        model.moveSelection(rows: 0, columns: -1)
        #expect(model.selectedIndex == 0)

        let last = model.visibleEmoji.count - 1
        model.select(index: last)
        model.moveSelection(rows: 0, columns: 1)
        #expect(model.selectedIndex == last)
    }

    @Test("every emoji is reachable with the arrow keys alone")
    func everyCellIsReachableByKeyboard() {
        let model = EmojiPickerModel()
        model.selectedCategoryID = "smileys"
        var visited: Set<Int> = [model.selectedIndex]
        for _ in 0..<model.visibleEmoji.count {
            model.moveSelection(rows: 0, columns: 1)
            visited.insert(model.selectedIndex)
        }
        #expect(visited.count == model.visibleEmoji.count)
    }

    /// A grid with several rows whose last row is not full: the layout where
    /// vertical movement has edge cases.
    private func modelWithPartialLastRow() throws -> EmojiPickerModel {
        let model = EmojiPickerModel()
        model.selectedCategoryID = "smileys"
        let count = model.visibleEmoji.count
        try #require(count > EmojiPickerModel.columns * 2)
        try #require(count % EmojiPickerModel.columns != 0, "smileys must not fill its last row")
        return model
    }

    @Test("up from the first row and down from the last row do not move the highlight")
    func verticalMovementStopsAtTheEdges() throws {
        let model = try modelWithPartialLastRow()
        let count = model.visibleEmoji.count
        let columns = EmojiPickerModel.columns

        model.select(index: 2)
        model.moveSelection(rows: -1, columns: 0)
        #expect(model.selectedIndex == 2)

        // First cell of the last row: pressing down must not slide sideways.
        let lastRowStart = (count - 1) / columns * columns
        model.select(index: lastRowStart)
        model.moveSelection(rows: 1, columns: 0)
        #expect(model.selectedIndex == lastRowStart)
    }

    @Test("down into a shorter last row lands on its final emoji")
    func downIntoShortRowLandsOnLastEmoji() throws {
        let model = try modelWithPartialLastRow()
        let count = model.visibleEmoji.count
        let columns = EmojiPickerModel.columns

        // The last column of the row above the last one has nothing beneath it.
        let lastRow = (count - 1) / columns
        model.select(index: (lastRow - 1) * columns + (columns - 1))
        model.moveSelection(rows: 1, columns: 0)
        #expect(model.selectedIndex == count - 1)
    }

    @Test("picking a category while searching clears the search so the category shows")
    func selectingACategoryClearsTheSearch() throws {
        let model = EmojiPickerModel()
        model.query = "rocket"
        let food = try #require(EmojiCatalog.categories.first { $0.id == "food" })

        model.selectCategory("food")

        #expect(model.query.isEmpty)
        #expect(model.selectedCategoryID == "food")
        #expect(model.visibleEmoji == food.emoji)
    }

    @Test func clearQueryRestoresCategory() {
        let model = EmojiPickerModel()
        model.selectedCategoryID = "food"
        let baseline = model.visibleEmoji.count
        model.query = "zzz-no-match"
        #expect(model.visibleEmoji.isEmpty || model.visibleEmoji.count < baseline)
        model.clearQuery()
        #expect(model.visibleEmoji.count == baseline)
    }
}

@Suite("PanelSessionModel")
@MainActor
struct PanelSessionModelTests {
    @Test func resetReturnsToClipboard() async throws {
        let paths = try temporaryPaths()
        defer { try? FileManager.default.removeItem(at: paths.root) }
        let store = HistoryStore(
            index: try FileHistoryIndexStore(url: paths.indexURL),
            blobs: try FileBlobStore(directory: paths.blobsDirectory),
            maxItems: 25
        )
        let history = HistoryPanelModel(store: store)
        let session = PanelSessionModel(history: history)
        session.mode = .emoji
        session.reset()
        #expect(session.mode == .clipboard)
    }
}

@MainActor
private func temporaryPaths() throws -> (root: URL, indexURL: URL, blobsDirectory: URL) {
    let root = FileManager.default.temporaryDirectory
        .appendingPathComponent("ClipboardX-UITests-\(UUID().uuidString)", isDirectory: true)
    let blobs = root.appendingPathComponent("blobs", isDirectory: true)
    try FileManager.default.createDirectory(at: blobs, withIntermediateDirectories: true)
    return (root, root.appendingPathComponent("history.json"), blobs)
}
