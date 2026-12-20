import Foundation
import Testing
@testable import ClipboardCore

@Suite("SearchFolding")
struct SearchFoldingTests {
    @Test("folding ignores case, diacritics and full-width forms")
    func foldsCaseDiacriticsAndWidth() {
        #expect(SearchFolding.fold("Hello World") == "hello world")
        #expect(SearchFolding.fold("Crème Brûlée") == "creme brulee")
        #expect(SearchFolding.fold("ＡＢＣ１２３") == "abc123")
    }

    @Test("folding handles the Turkish dotted and dotless I")
    func foldsTurkishI() {
        // "İ".lowercased() is "i" + U+0307, which a plain lowercase compare misses.
        #expect(SearchFolding.fold("İstanbul") == "istanbul")
        #expect(SearchFolding.fold("ISTANBUL") == "istanbul")
        #expect(SearchFolding.fold("Kadıköy") == "kadikoy")
        #expect(SearchFolding.fold("ŞİŞLİ") == "sisli")
    }

    @Test("folding is idempotent, so re-folding stored text is harmless")
    func foldIsIdempotent() {
        for sample in ["İstanbul Kadıköy", "Crème Brûlée", "plain ascii", "日本語 テキスト", "🎉 party"] {
            let once = SearchFolding.fold(sample)
            #expect(SearchFolding.fold(once) == once)
        }
    }

    @Test("searchText is stored folded")
    func searchTextIsFolded() {
        #expect(ClipboardPreview.searchText(from: "İstanbul Çağrı") == "istanbul cagri")
    }
}

@Suite("HistoryFilter folding and word boundaries")
struct HistoryFilterFoldingTests {
    private func item(_ raw: String) -> ClipboardItem {
        makeFilterItem(searchText: ClipboardPreview.searchText(from: raw), previewText: raw)
    }

    @Test("a query matches regardless of case for non-ASCII capitals")
    func caseInsensitiveBeyondASCII() {
        let items = [item("İstanbul Kadıköy ŞİŞLİ")]
        for query in ["istanbul", "İstanbul", "ISTANBUL", "şişli", "sisli", "kadikoy", "KADIKÖY"] {
            #expect(HistoryFilter.apply(query, to: items).count == 1, "query: \(query)")
        }
    }

    @Test("a query matches with or without diacritics on either side")
    func diacriticInsensitive() {
        let items = [item("Crème brûlée"), item("resume.pdf")]
        #expect(HistoryFilter.apply("creme", to: items).count == 1)
        #expect(HistoryFilter.apply("BRÛLÉE", to: items).count == 1)
        #expect(HistoryFilter.apply("résumé", to: items).count == 1)
    }

    @Test("items indexed before folding existed match once the store has loaded them")
    @MainActor
    func legacyLowercasedIndexMatchesAfterLoad() {
        // What 1.1.0 wrote to disk for "İstanbul Çağrı": lowercased, not folded.
        let legacy = makeFilterItem(searchText: "İstanbul Çağrı".lowercased())
        let store = HistoryStore(
            index: InMemoryHistoryIndexStore(initial: [legacy]),
            blobs: InMemoryBlobStore()
        )
        store.load()
        #expect(HistoryFilter.apply("istanbul", to: store.items).count == 1)
        #expect(HistoryFilter.apply("çağrı", to: store.items).count == 1)
    }

    @Test("a match after a newline or tab ranks as a word prefix, not a substring")
    func whitespaceIsAWordBoundary() {
        let substring = makeFilterItem(searchText: "xxbar")
        let afterNewline = makeFilterItem(searchText: "foo\nbar")
        let afterTab = makeFilterItem(searchText: "foo\tbar")
        let result = HistoryFilter.apply("bar", to: [substring, afterNewline, afterTab])
        #expect(result.map(\.searchText) == ["foo\nbar", "foo\tbar", "xxbar"])
    }

    @Test("a query that starts a later word outranks one buried inside a word")
    func laterWordStartCountsAsWordPrefix() {
        // "bar" first appears mid-word in "foobar bar", then starts a word.
        let buried = makeFilterItem(searchText: "rebar")
        let laterWord = makeFilterItem(searchText: "foobar bar")
        let afterPunctuation = makeFilterItem(searchText: "crowbar/bar-stool")
        let result = HistoryFilter.apply("bar", to: [buried, laterWord, afterPunctuation])
        #expect(result.map(\.searchText) == ["foobar bar", "crowbar/bar-stool", "rebar"])
    }

    @Test("a text that only ever has the query mid-word stays a substring match")
    func repeatedMidWordMatchesStaySubstring() {
        let midWordTwice = makeFilterItem(searchText: "rebar crowbar")
        let wordStart = makeFilterItem(searchText: "a bar")
        let result = HistoryFilter.apply("bar", to: [midWordTwice, wordStart])
        #expect(result.map(\.searchText) == ["a bar", "rebar crowbar"])
    }
}

