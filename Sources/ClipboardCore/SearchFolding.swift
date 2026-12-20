import Foundation

/// The normal form both sides of a search are reduced to before comparing.
///
/// Lowercasing alone is not enough: `"İ".lowercased()` is `i` followed by a
/// combining dot, so a plain `"istanbul"` never matches `"İstanbul"`. Folding
/// case, diacritics and full-width forms — and treating the Turkish dotless
/// `ı` as `i` — makes a query match the way Spotlight and Finder do.
///
/// Folding is idempotent, so text that was already folded (or merely
/// lowercased by an older version) can safely be folded again.
public enum SearchFolding {
    public static func fold(_ text: String) -> String {
        text
            .folding(
                options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive],
                locale: nil
            )
            .replacingOccurrences(of: "ı", with: "i")
    }
}
