import ClipboardCore
import Foundation
import Testing

@Suite("EmojiCatalog")
struct EmojiCatalogTests {
    @Test func categoriesAreNonEmpty() {
        #expect(!EmojiCatalog.categories.isEmpty)
        for category in EmojiCatalog.categories {
            #expect(!category.emoji.isEmpty)
            #expect(!category.id.isEmpty)
        }
    }

    @Test func searchWithEmptyQueryReturnsCategory() {
        let smileys = EmojiCatalog.categories.first { $0.id == "smileys" }
        let result = EmojiCatalog.search("", in: smileys)
        #expect(result == smileys?.emoji)
    }

    @Test func searchMatchesNameHints() {
        let hearts = EmojiCatalog.search("heart")
        #expect(hearts.contains("❤️"))
    }

    @Test func searchMatchesUnicodeFormalName() {
        let rockets = EmojiCatalog.search("rocket")
        #expect(rockets.contains("🚀"))
        let dogs = EmojiCatalog.search("dog")
        #expect(dogs.contains("🐶") || dogs.contains("🐕"))
    }

    @Test("the flags category covers every region, not just the first hundred alphabetically")
    func flagsCategoryIsComplete() throws {
        let flags = try #require(EmojiCatalog.categories.first { $0.id == "flags" })
        // Spot-check regions from across the alphabet; the old list stopped at Guam.
        for flag in ["🇦🇫", "🇩🇪", "🇬🇧", "🇮🇳", "🇯🇵", "🇲🇽", "🇹🇷", "🇺🇦", "🇺🇸", "🇿🇼", "🇪🇺", "🇺🇳"] {
            #expect(flags.emoji.contains(flag), "missing \(flag)")
        }
        #expect(flags.emoji.count >= 250)
        #expect(Set(flags.emoji).count == flags.emoji.count)
        // The non-country flags still lead the category.
        #expect(flags.emoji.prefix(4) == ["🏳️", "🏴", "🏁", "🚩"])
    }

    @Test("country flags are found by country name and by the word flag")
    func searchFindsFlagsByCountryName() {
        #expect(EmojiCatalog.search("germany").contains("🇩🇪"))
        #expect(EmojiCatalog.search("Japan").contains("🇯🇵"))
        #expect(EmojiCatalog.search("turkey").contains("🇹🇷"))
        #expect(EmojiCatalog.search("usa").contains("🇺🇸"))
        #expect(EmojiCatalog.search("united kingdom").contains("🇬🇧"))
        let flags = EmojiCatalog.search("flag")
        #expect(flags.contains("🇩🇪"))
        #expect(flags.contains("🏁"))
    }

    @Test("invisible joiners and selectors in an emoji's name are not searchable")
    func searchIgnoresStructuralCodePoints() {
        // "🐻‍❄️" is BEAR FACE + ZERO WIDTH JOINER + SNOWFLAKE + VARIATION SELECTOR-16.
        #expect(EmojiCatalog.search("joiner").isEmpty)
        #expect(EmojiCatalog.search("selector").isEmpty)
        #expect(EmojiCatalog.search("16").isEmpty)
        #expect(EmojiCatalog.search("regional").isEmpty)
        #expect(EmojiCatalog.search("indicator").isEmpty)
        // The meaningful parts of the same names still match.
        #expect(EmojiCatalog.search("snowflake").contains("🐻‍❄️"))
        #expect(EmojiCatalog.search("bear").contains("🐻‍❄️"))
    }

    @Test("emoji search ignores case and diacritics in the query")
    func searchFoldsTheQuery() {
        #expect(EmojiCatalog.search("ROCKET").contains("🚀"))
        #expect(EmojiCatalog.search("Türkiye").contains("🇹🇷") || EmojiCatalog.search("turkey").contains("🇹🇷"))
    }

    @Test func allEmojiDeduplicates() {
        let all = EmojiCatalog.allEmoji
        #expect(Set(all).count == all.count)
        #expect(all.count > 100)
    }
}

@Suite("PanelMode")
struct PanelModeTests {
    @Test func hasClipboardAndEmoji() {
        #expect(PanelMode.allCases.map(\.rawValue) == ["clipboard", "emoji"])
    }
}
