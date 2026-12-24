import Foundation

/// Keeps character names that are also ordinary words from being translated: "Hope, get down!" must not
/// become "أمل، انزل!". Each name is swapped for a short code the on-device model leaves alone, and the
/// Arabic spelling is put back afterwards.
///
/// Only names Apple's model was seen to translate as words are listed (measured 2026-12-24, macOS 27.2);
/// it already spells the others. The user's own corrections of a name are added to them.
nonisolated struct NameShield: Sendable {
    struct Shielded: Equatable, Sendable {
        /// What to translate, with codes instead of names; the original when it has none.
        let text: String
        /// Arabic spellings, in the order of the codes X1, X2…
        let names: [String]
    }

    private let spellings: [String: String]

    /// - Parameter corrections: The user's fixes; those that look like a name count as one.
    init(corrections: [Correction] = [], pair: LanguagePair) {
        var spellings = pair.source.hasPrefix("en") && pair.target.hasPrefix("ar") ? Self.arabic : [:]
        for correction in corrections where correction.pair == pair && Self.looksLikeName(correction.original) {
            spellings[correction.original.trimmingCharacters(in: .whitespaces)] = correction.translation
        }
        self.spellings = spellings
    }

    /// One word with a capital first letter and small ones after it.
    static func looksLikeName(_ text: String) -> Bool {
        let word = text.trimmingCharacters(in: .whitespaces)
        guard word.count >= 2, let first = word.first, first.isUppercase else { return false }
        return word.dropFirst().allSatisfy(\.isLowercase)
    }

    func shield(_ text: String) -> Shielded {
        let plain = Shielded(text: text, names: [])
        // The line already has something like a code in it.
        guard !spellings.isEmpty, text.firstMatch(of: /X\d/) == nil else { return plain }
        let words = Self.words(in: text)
        // Titles and menus capitalize everything, which says nothing about names.
        let isTitle = words.count >= 3 && words.allSatisfy { $0.text.first?.isUppercase ?? false }
        var names: [String] = [], codes: [String: String] = [:]
        var result = "", copied = text.startIndex
        for (index, word) in words.enumerated() {
            let name = word.text.count > 1 && word.text.allSatisfy(\.isUppercase) ? word.text.capitalized : word.text
            guard let spelling = spellings[name],
                  Self.isName(at: index, in: words, of: text, isTitle: isTitle) else { continue }
            if codes[name] == nil {
                names.append(spelling)
                codes[name] = "X\(names.count)"
            }
            result += text[copied..<word.range.lowerBound] + codes[name]!
            copied = word.range.upperBound
        }
        return names.isEmpty ? plain : Shielded(text: result + text[copied...], names: names)
    }

    /// `nil` when the model lost a code: a name must not vanish from the line.
    static func restore(_ translation: String, _ shielded: Shielded) -> String? {
        var result = translation
        // From the last: X1 is also the start of X10.
        for (index, name) in shielded.names.enumerated().reversed() {
            let code = "X\(index + 1)", spelled = "إكس\(index + 1)"
            guard result.contains(code) || result.contains(spelled) else { return nil }
            result = result.replacingOccurrences(of: code, with: name).replacingOccurrences(of: spelled, with: name)
        }
        return result
    }

    // MARK: Finding names

    private struct Word {
        let text: String
        let range: Range<String.Index>
    }

    private static func words(in text: String) -> [Word] {
        text.matches(of: /\p{L}+/).map { Word(text: String($0.output), range: $0.range) }
    }

    /// Mid-sentence a capital letter is enough. The first word always has one, so it must also be
    /// called or named: "Hope, …", "Hope: …", "Hope!", "Hope's …".
    private static func isName(at index: Int, in words: [Word], of text: String, isTitle: Bool) -> Bool {
        let word = words[index]
        let after = text[word.range.upperBound...]
        let isShouted = word.text.allSatisfy(\.isUppercase)
        if index == 0, after.first == ":" { return true }
        guard !isTitle, !isShouted else { return false }
        // "Hope Harbor" is a place or a full name, which the model spells by itself.
        if index + 1 < words.count, isCapitalized(words[index + 1].text),
           text[word.range.upperBound..<words[index + 1].range.lowerBound] == " " { return false }
        guard startsSentence(index, in: words, of: text) else {
            let follows = text[words[index - 1].range.upperBound..<word.range.lowerBound] == " "
            return !(follows && isCapitalized(words[index - 1].text) && !startsSentence(index - 1, in: words, of: text))
        }
        return after.first.map { ",!".contains($0) } == true || after.hasPrefix("'s ") || after.hasPrefix("’s ")
    }

    private static func startsSentence(_ index: Int, in words: [Word], of text: String) -> Bool {
        guard index > 0 else { return true }
        return text[words[index - 1].range.upperBound..<words[index].range.lowerBound].contains { ".!?…:-–—\"“".contains($0) }
    }

    /// "I" is always a capital and says nothing.
    private static func isCapitalized(_ word: String) -> Bool { word != "I" && word.first?.isUppercase ?? false }

    // Left out on purpose: names the model spells well (a code hides that Grace is a woman), months, titles (King, Major) and words often capitalized in place names (Church, Forest).
    private static let arabic: [String: String] = [
        "Hope": "هوب", "Hunter": "هنتر",
        "Rich": "ريتش", "Dawn": "داون", "Summer": "سمر", "Autumn": "أوتم", "Angel": "أنجل", "Star": "ستار",
        "Pearl": "بيرل", "Jade": "جايد", "Ivy": "آيفي", "Olive": "أوليف", "Ginger": "جينجر", "Harmony": "هارموني",
        "Destiny": "ديستيني", "Trinity": "ترينيتي", "Serenity": "سيرينيتي", "Charity": "تشاريتي",
        "Patience": "بيشنس", "Prudence": "برودنس", "Mercy": "ميرسي", "Honor": "أونور", "Page": "بيج", "Cook": "كوك",
        "Shepherd": "شيبرد", "Stone": "ستون", "Steel": "ستيل", "Wolf": "وولف", "Hawk": "هوك", "Raven": "رافين",
        "Bear": "بير", "Ghost": "غوست", "Soap": "سوب", "Price": "برايس", "Rusty": "راستي", "Stormy": "ستورمي",
        "Blaze": "بليز", "Ace": "إيس", "Chance": "تشانس", "Lucky": "لاكي", "Art": "آرت", "Skip": "سكيب",
        "Chip": "تشيب", "Dean": "دين", "Noble": "نوبل", "Trip": "تريب", "Winter": "وينتر", "Snow": "سنو",
        "Black": "بلاك", "White": "وايت", "Green": "غرين", "Gray": "غراي", "Young": "يونغ", "Strong": "سترونغ",
        "Wise": "وايز"
    ]
}
