import Foundation

/// A named group of emoji characters shown in the picker.
public struct EmojiCategory: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let symbol: String
    public let emoji: [String]

    public init(id: String, name: String, symbol: String, emoji: [String]) {
        self.id = id
        self.name = name
        self.symbol = symbol
        self.emoji = emoji
    }
}

/// Offline Apple-color emoji catalog used by the popup's Emoji tab.
public enum EmojiCatalog {
    public static let categories: [EmojiCategory] = [
        EmojiCategory(
            id: "smileys",
            name: "Smileys",
            symbol: "😀",
            emoji: [
                "😀", "😃", "😄", "😁", "😆", "😅", "🤣", "😂", "🙂", "🙃",
                "😉", "😊", "😇", "🥰", "😍", "🤩", "😘", "😗", "☺️", "😚",
                "😙", "🥲", "😋", "😛", "😜", "🤪", "😝", "🤑", "🤗", "🤭",
                "🤫", "🤔", "🤐", "🤨", "😐", "😑", "😶", "🫥", "😏", "😒",
                "🙄", "😬", "😮‍💨", "🤥", "😌", "😔", "😪", "🤤", "😴", "😷",
                "🤒", "🤕", "🤢", "🤮", "🥵", "🥶", "🥴", "😵", "🤯", "🤠",
                "🥳", "🥸", "😎", "🤓", "🧐", "😕", "🫤", "😟", "🙁", "☹️",
                "😮", "😯", "😲", "😳", "🥺", "😦", "😧", "😨", "😰", "😥",
                "😢", "😭", "😱", "😖", "😣", "😞", "😓", "😩", "😫", "🥱",
                "😤", "😡", "😠", "🤬", "😈", "👿", "💀", "☠️", "💩", "🤡",
            ]
        ),
        EmojiCategory(
            id: "people",
            name: "People",
            symbol: "👋",
            emoji: [
                "👋", "🤚", "🖐️", "✋", "🖖", "🫱", "🫲", "👌", "🤌", "🤏",
                "✌️", "🤞", "🫰", "🤟", "🤘", "🤙", "👈", "👉", "👆", "🖕",
                "👇", "☝️", "👍", "👎", "✊", "👊", "🤛", "🤜", "👏", "🙌",
                "🫶", "👐", "🤲", "🤝", "🙏", "✍️", "💅", "🤳", "💪", "🦾",
                "🦵", "🦶", "👂", "👃", "🧠", "👀", "👁️", "👅", "👄", "🫦",
                "👶", "🧒", "👦", "👧", "🧑", "👱", "👨", "🧔", "👩", "🧓",
                "👴", "👵", "🙍", "🙎", "🙅", "🙆", "💁", "🙋", "🧏", "🙇",
                "🤦", "🤷", "👮", "🕵️", "💂", "🥷", "👷", "🫅", "🤴", "👸",
                "👳", "👲", "🧕", "🤵", "👰", "🤰", "🤱", "👼", "🎅", "🤶",
                "🦸", "🦹", "🧙", "🧚", "🧛", "🧜", "🧝", "🧞", "🧟", "💆",
            ]
        ),
        EmojiCategory(
            id: "animals",
            name: "Animals",
            symbol: "🐶",
            emoji: [
                "🐶", "🐱", "🐭", "🐹", "🐰", "🦊", "🐻", "🐼", "🐻‍❄️", "🐨",
                "🐯", "🦁", "🐮", "🐷", "🐽", "🐸", "🐵", "🙈", "🙉", "🙊",
                "🐒", "🐔", "🐧", "🐦", "🐤", "🐣", "🐥", "🦆", "🦅", "🦉",
                "🦇", "🐺", "🐗", "🐴", "🦄", "🐝", "🪱", "🐛", "🦋", "🐌",
                "🐞", "🐜", "🪰", "🪲", "🪳", "🦟", "🦗", "🕷️", "🕸️", "🦂",
                "🐢", "🐍", "🦎", "🦖", "🦕", "🐙", "🦑", "🦐", "🦞", "🦀",
                "🐡", "🐠", "🐟", "🐬", "🐳", "🐋", "🦈", "🐊", "🐅", "🐆",
                "🦓", "🦍", "🦧", "🦣", "🐘", "🦛", "🦏", "🐪", "🐫", "🦒",
                "🦘", "🦬", "🐃", "🐂", "🐄", "🐎", "🐖", "🐏", "🐑", "🦙",
                "🐐", "🦌", "🐕", "🐩", "🦮", "🐕‍🦺", "🐈", "🐈‍⬛", "🪶", "🐓",
            ]
        ),
        EmojiCategory(
            id: "food",
            name: "Food",
            symbol: "🍎",
            emoji: [
                "🍎", "🍐", "🍊", "🍋", "🍌", "🍉", "🍇", "🍓", "🫐", "🍈",
                "🍒", "🍑", "🥭", "🍍", "🥥", "🥝", "🍅", "🍆", "🥑", "🥦",
                "🥬", "🥒", "🌶️", "🫑", "🌽", "🥕", "🫒", "🧄", "🧅", "🥔",
                "🍠", "🥐", "🥯", "🍞", "🥖", "🥨", "🧀", "🥚", "🍳", "🧈",
                "🥞", "🧇", "🥓", "🥩", "🍗", "🍖", "🦴", "🌭", "🍔", "🍟",
                "🍕", "🫓", "🥪", "🥙", "🧆", "🌮", "🌯", "🫔", "🥗", "🥘",
                "🫕", "🥫", "🍝", "🍜", "🍲", "🍛", "🍣", "🍱", "🥟", "🦪",
                "🍤", "🍙", "🍚", "🍘", "🍥", "🥠", "🥮", "🍢", "🍡", "🍧",
                "🍨", "🍦", "🥧", "🧁", "🍰", "🎂", "🍮", "🍭", "🍬", "🍫",
                "🍿", "🍩", "🍪", "🌰", "🥜", "🍯", "🥛", "🍼", "☕", "🍵",
            ]
        ),
        EmojiCategory(
            id: "travel",
            name: "Travel",
            symbol: "✈️",
            emoji: [
                "🚗", "🚕", "🚙", "🚌", "🚎", "🏎️", "🚓", "🚑", "🚒", "🚐",
                "🛻", "🚚", "🚛", "🚜", "🦯", "🦽", "🦼", "🛴", "🚲", "🛵",
                "🏍️", "🛺", "🚨", "🚔", "🚍", "🚘", "🚖", "🚡", "🚠", "🚟",
                "🚃", "🚋", "🚞", "🚝", "🚄", "🚅", "🚈", "🚂", "🚆", "🚇",
                "🚊", "🚉", "✈️", "🛫", "🛬", "🛩️", "💺", "🛰️", "🚀", "🛸",
                "🚁", "🛶", "⛵", "🚤", "🛥️", "🛳️", "⛴️", "🚢", "⚓", "🪝",
                "⛽", "🚧", "🚦", "🚥", "🚏", "🗺️", "🗿", "🗽", "🗼", "🏰",
                "🏯", "🏟️", "🎡", "🎢", "🎠", "⛲", "⛱️", "🏖️", "🏝️", "🏜️",
                "🌋", "⛰️", "🏔️", "🗻", "🏕️", "⛺", "🏠", "🏡", "🏘️", "🏚️",
                "🏗️", "🏭", "🏢", "🏬", "🏣", "🏤", "🏥", "🏦", "🏨", "🏪",
            ]
        ),
        EmojiCategory(
            id: "objects",
            name: "Objects",
            symbol: "💡",
            emoji: [
                "⌚", "📱", "📲", "💻", "⌨️", "🖥️", "🖨️", "🖱️", "🖲️", "🕹️",
                "🗜️", "💽", "💾", "💿", "📀", "📼", "📷", "📸", "📹", "🎥",
                "📽️", "🎞️", "📞", "☎️", "📟", "📠", "📺", "📻", "🎙️", "🎚️",
                "🎛️", "🧭", "⏱️", "⏲️", "⏰", "🕰️", "⌛", "⏳", "📡", "🔋",
                "🔌", "💡", "🔦", "🕯️", "🪔", "🧯", "🛢️", "💸", "💵", "💴",
                "💶", "💷", "🪙", "💰", "💳", "💎", "⚖️", "🪜", "🧰", "🪛",
                "🔧", "🔨", "⚒️", "🛠️", "⛏️", "🪚", "🔩", "⚙️", "🪤", "🧱",
                "⛓️", "🧲", "🔫", "💣", "🧨", "🪓", "🔪", "🗡️", "⚔️", "🛡️",
                "🚬", "⚰️", "🪦", "⚱️", "🏺", "🔮", "📿", "🧿", "💈", "⚗️",
                "🔭", "🔬", "🕳️", "🩹", "🩺", "💊", "💉", "🩸", "🧬", "🦠",
            ]
        ),
        EmojiCategory(
            id: "symbols",
            name: "Symbols",
            symbol: "💜",
            emoji: [
                "❤️", "🧡", "💛", "💚", "💙", "💜", "🖤", "🤍", "🤎", "💔",
                "❣️", "💕", "💞", "💓", "💗", "💖", "💘", "💝", "💟", "☮️",
                "✝️", "☪️", "🕉️", "☸️", "✡️", "🔯", "🕎", "☯️", "☦️", "🛐",
                "⛎", "♈", "♉", "♊", "♋", "♌", "♍", "♎", "♏", "♐",
                "♑", "♒", "♓", "🆔", "⚛️", "🉑", "☢️", "☣️", "📴", "📳",
                "🈶", "🈚", "🈸", "🈺", "🈷️", "✴️", "🆚", "💮", "🉐", "㊙️",
                "㊗️", "🈴", "🈵", "🈹", "🈲", "🅰️", "🅱️", "🆎", "🆑", "🅾️",
                "🆘", "❌", "⭕", "🛑", "⛔", "📛", "🚫", "💯", "💢", "♨️",
                "🚷", "🚯", "🚳", "🚱", "🔞", "📵", "🚭", "❗", "❕", "❓",
                "❔", "‼️", "⁉️", "🔅", "🔆", "〽️", "⚠️", "🚸", "🔱", "⚜️",
            ]
        ),
        EmojiCategory(
            id: "flags",
            name: "Flags",
            symbol: "🏳️",
            emoji: ["🏳️", "🏴", "🏁", "🚩", "🏳️‍🌈", "🏳️‍⚧️"] + regionFlags
        ),
    ]

    // MARK: - Flags

    /// Region codes that have an emoji flag: ISO 3166-1 plus the handful of
    /// extra codes Unicode recommends (the set every supported macOS draws).
    ///
    /// Kept as codes rather than ~260 glyph literals so the list is easy to
    /// audit, and so each flag's searchable country name comes from the same
    /// source as the flag itself.
    static let flagRegionCodes: [String] = """
        AC AD AE AF AG AI AL AM AO AQ AR AS AT AU AW AX AZ BA BB BD BE BF BG BH BI BJ BL BM BN BO
        BQ BR BS BT BV BW BY BZ CA CC CD CF CG CH CI CK CL CM CN CO CP CR CU CV CW CX CY CZ DE DG
        DJ DK DM DO DZ EA EC EE EG EH ER ES ET EU FI FJ FK FM FO FR GA GB GD GE GF GG GH GI GL GM
        GN GP GQ GR GS GT GU GW GY HK HM HN HR HT HU IC ID IE IL IM IN IO IQ IR IS IT JE JM JO JP
        KE KG KH KI KM KN KP KR KW KY KZ LA LB LC LI LK LR LS LT LU LV LY MA MC MD ME MF MG MH MK
        ML MM MN MO MP MQ MR MS MT MU MV MW MX MY MZ NA NC NE NF NG NI NL NO NP NR NU NZ OM PA PE
        PF PG PH PK PL PM PN PR PS PT PW PY QA RE RO RS RU RW SA SB SC SD SE SG SH SI SJ SK SL SM
        SN SO SR SS ST SV SX SY SZ TA TC TD TF TG TH TJ TK TL TM TN TO TR TT TV TW TZ UA UG UM UN
        US UY UZ VA VC VE VG VI VN VU WF WS XK YE YT ZA ZM ZW
        """.split(whereSeparator: \.isWhitespace).map(String.init)

    /// Extra search words for regions people know by another name.
    private static let regionAliases: [String: [String]] = [
        "AE": ["uae", "emirates"],
        "CI": ["ivory coast"],
        "CZ": ["czech republic"],
        "GB": ["uk", "britain", "great britain"],
        "NL": ["holland"],
        "TR": ["turkey", "turkiye"],
        "US": ["usa", "america"],
    ]

    private static let englishLocale = Locale(identifier: "en_US")

    /// The flag emoji for a two-letter region code: each letter maps onto its
    /// regional-indicator symbol.
    static func flag(forRegionCode code: String) -> String {
        String(String.UnicodeScalarView(code.unicodeScalars.compactMap {
            Unicode.Scalar(regionalIndicatorBase + $0.value - asciiUppercaseA)
        }))
    }

    /// The region code behind a flag emoji, or `nil` for anything else.
    static func regionCode(ofFlag emoji: String) -> String? {
        let scalars = Array(emoji.unicodeScalars)
        let indicators = regionalIndicatorBase...(regionalIndicatorBase + 25)
        guard scalars.count == 2, scalars.allSatisfy({ indicators.contains($0.value) }) else { return nil }
        return String(String.UnicodeScalarView(scalars.compactMap {
            Unicode.Scalar($0.value - regionalIndicatorBase + asciiUppercaseA)
        }))
    }

    private static let regionalIndicatorBase: UInt32 = 0x1F1E6
    private static let asciiUppercaseA: UInt32 = 65

    /// United Nations first, then every region ordered by its English name.
    private static let regionFlags: [String] = {
        func name(_ code: String) -> String {
            englishLocale.localizedString(forRegionCode: code) ?? code
        }
        let sorted = flagRegionCodes.filter { $0 != "UN" }.sorted { left, right in
            let order = name(left).compare(
                name(right), options: [.caseInsensitive, .diacriticInsensitive], locale: englishLocale
            )
            return order == .orderedSame ? left < right : order == .orderedAscending
        }
        return (["UN"] + sorted).map(flag(forRegionCode:))
    }()

    private static func regionSearchWords(for code: String) -> [String] {
        var words = ["flag", code]
        if let english = englishLocale.localizedString(forRegionCode: code) {
            words.append(english)
        }
        // Also findable in the user's own language ("almanya", "allemagne").
        if let local = Locale.current.localizedString(forRegionCode: code) {
            words.append(local)
        }
        words.append(contentsOf: regionAliases[code] ?? [])
        return words
    }

    // MARK: - Search

    /// Every emoji across all categories, de-duplicated in catalog order.
    public static var allEmoji: [String] {
        var seen = Set<String>()
        var result: [String] = []
        for category in categories {
            for item in category.emoji where seen.insert(item).inserted {
                result.append(item)
            }
        }
        return result
    }

    /// Filters the catalog. Empty query returns every emoji in `category`, or
    /// the full catalog when `category` is `nil`.
    ///
    /// Matching ignores case and diacritics and uses:
    /// - literal substring of the emoji itself
    /// - Unicode formal names via `Any-Name` (e.g. "grinning face")
    /// - country names for flags (e.g. "germany")
    /// - a small set of common English aliases
    public static func search(_ query: String, in category: EmojiCategory? = nil) -> [String] {
        let source = category?.emoji ?? allEmoji
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return source }

        let needle = folded(trimmed)
        let tokens = needle.split { $0.isWhitespace || $0 == "-" || $0 == "_" }
            .map(String.init)
            .filter { !$0.isEmpty }

        return source.filter { emoji in
            if emoji.localizedCaseInsensitiveContains(trimmed) { return true }
            let haystack = searchableText(for: emoji)
            if haystack.contains(needle) { return true }
            // Multi-word queries: every token must appear somewhere in the name.
            if tokens.count > 1 {
                return tokens.allSatisfy { haystack.contains($0) }
            }
            return false
        }
    }

    /// `SearchFolding` plus straight apostrophes, so "cote d'ivoire" matches
    /// the typographic apostrophe in the region's proper name.
    private static func folded(_ text: String) -> String {
        SearchFolding.fold(text).replacingOccurrences(of: "’", with: "'")
    }

    private static func searchableText(for emoji: String) -> String {
        searchableTextLock.lock()
        defer { searchableTextLock.unlock() }
        if let cached = searchableTextCache[emoji] { return cached }
        var parts: [String] = nameHints[emoji] ?? []
        if let code = regionCode(ofFlag: emoji) {
            // A flag's Unicode name is only "regional indicator symbol letter
            // T / R", which nobody types; its country name is what matters.
            parts.append(contentsOf: regionSearchWords(for: code))
        } else {
            parts.append(contentsOf: unicodeNameTokens(for: emoji))
        }
        let text = folded(parts.joined(separator: " "))
        searchableTextCache[emoji] = text
        return text
    }

    /// Cached name + alias haystacks so typing does not re-transform every glyph.
    private static var searchableTextCache: [String: String] = [:]
    private static let searchableTextLock = NSLock()

    /// Code points that hold an emoji sequence together but say nothing about
    /// what it depicts; their names must not become search hits.
    private static let structuralNamePrefixes = [
        "zero width joiner", "variation selector", "regional indicator symbol letter",
        "tag ", "cancel tag",
    ]

    /// Turns `😀` into tokens like `grinning`, `face` via ICU `Any-Name`.
    private static func unicodeNameTokens(for emoji: String) -> [String] {
        let mutable = NSMutableString(string: emoji)
        guard CFStringTransform(mutable, nil, "Any-Name" as CFString, false) else {
            return []
        }
        // e.g. "\\N{BEAR FACE}\\N{ZERO WIDTH JOINER}\\N{SNOWFLAKE}\\N{VARIATION SELECTOR-16}"
        return (mutable as String)
            .components(separatedBy: "\\N{")
            .map { $0.replacingOccurrences(of: "}", with: "").lowercased() }
            .filter { name in
                !name.isEmpty && !structuralNamePrefixes.contains { name.hasPrefix($0) }
            }
            .flatMap { name in name.split { !$0.isLetter && !$0.isNumber }.map(String.init) }
            .filter { $0.count > 1 }
    }

    /// Lightweight aliases for queries that do not appear in Unicode names.
    private static let nameHints: [String: [String]] = [
        "😀": ["smile", "happy"],
        "😂": ["joy", "laugh", "lol", "tears"],
        "❤️": ["heart", "love"],
        "🔥": ["fire", "lit", "hot"],
        "👍": ["thumbs", "like", "yes", "ok"],
        "👎": ["thumbs", "dislike", "no"],
        "🎉": ["party", "celebrate", "tada"],
        "✨": ["sparkles", "shine"],
        "🚀": ["rocket", "launch"],
        "🐶": ["dog", "puppy"],
        "🐱": ["cat", "kitten"],
        "🍎": ["apple"],
        "☕": ["coffee", "tea"],
        "✈️": ["plane", "flight", "airplane"],
        "💡": ["idea", "bulb"],
        "👋": ["wave", "hello", "hi", "bye"],
        "🙏": ["pray", "please", "thanks", "thank"],
        "💯": ["hundred", "perfect"],
        "😎": ["cool", "sunglasses"],
        "🥳": ["party", "celebrate"],
        "😊": ["smile", "blush", "happy"],
        "🤣": ["rofl", "laugh", "lol"],
        "😍": ["love", "heart", "eyes"],
        "🤔": ["think", "hmm"],
        "😭": ["cry", "sad", "tears"],
        "😉": ["wink"],
        "🎂": ["cake", "birthday"],
        "🍕": ["pizza"],
        "🍺": ["beer", "drink"],
        "🏠": ["home", "house"],
        "⭐": ["star"],
        "✅": ["check", "done", "yes"],
        "❌": ["x", "no", "cross"],
    ]
}
