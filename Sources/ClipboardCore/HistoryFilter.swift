import Foundation

/// Substring search over history rows, ranked so the most obvious matches lead.
/// Matching ignores case and diacritics (see `SearchFolding`).
public enum HistoryFilter {
    private enum Rank: Int {
        case prefix = 0
        case wordPrefix = 1
        case substring = 2
    }

    /// Returns the items matching `query`, best matches first, recency breaking
    /// ties. An empty or whitespace-only query returns everything unchanged.
    public static func apply(_ query: String, to items: [ClipboardItem]) -> [ClipboardItem] {
        let needle = SearchFolding.fold(query.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !needle.isEmpty else { return items }

        let ranked: [(item: ClipboardItem, rank: Rank, position: Int)] = items.enumerated()
            .compactMap { position, item in
                // `searchText` is already folded: at insert by `ClipboardPreview`,
                // and at load by `HistoryStore` for entries from older versions.
                guard let rank = rank(of: needle, in: item.searchText) else { return nil }
                return (item, rank, position)
            }

        return ranked
            .sorted { left, right in
                if left.rank != right.rank { return left.rank.rawValue < right.rank.rawValue }
                return left.position < right.position
            }
            .map(\.item)
    }

    private static func rank(of needle: String, in haystack: String) -> Rank? {
        guard let first = haystack.range(of: needle) else { return nil }
        if first.lowerBound == haystack.startIndex { return .prefix }
        if startsWord(first.lowerBound, in: haystack) { return .wordPrefix }
        // The first occurrence sits inside a word, but a later one may still
        // start a word ("foobar bar" for "bar"): the best occurrence counts.
        let rest = haystack[first.upperBound...]
        if rest.ranges(of: needle).contains(where: { startsWord($0.lowerBound, in: haystack) }) {
            return .wordPrefix
        }
        return .substring
    }

    /// Whether the character before `index` separates words. `index` must not
    /// be the start of the string.
    private static func startsWord(_ index: String.Index, in text: String) -> Bool {
        let before = text[text.index(before: index)]
        return before.isWhitespace || before.isPunctuation || before.isSymbol
    }
}
