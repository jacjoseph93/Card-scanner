import Foundation

enum Language: String, Codable, CaseIterable {
    case english = "en", japanese = "ja", traditionalChinese = "zh-tw", simplifiedChinese = "zh-cn"

    var label: String {
        switch self {
        case .english: "English"
        case .japanese: "Japanese"
        case .traditionalChinese: "Chinese (Traditional)"
        case .simplifiedChinese: "Chinese (Simplified)"
        }
    }
}

struct CardSet {
    let id: String
    /// As printed on the card. A few sets go by two.
    let codes: [String]
    let printed: Int, date: String, series: String
    let en: String, ja: String, tw: String, cn: String
    let asian: Bool

    func name(_ language: Language) -> String {
        let own = switch language {
        case .english: en
        case .japanese: ja
        case .traditionalChinese: tw
        case .simplifiedChinese: cn
        }
        return own.isEmpty ? [en, ja, tw, cn].first { !$0.isEmpty } ?? id : own
    }
}

struct Card {
    let index: Int, set: Int
    let local: String, kind: String, rarity: String
    let hp: Int, dex: [Int]
    /// One letter for the energy type, G for Grass and so on. Empty for Trainers.
    let type: String
    /// "-" and sometimes more when the price service does not know this card, otherwise empty.
    let suffix: String
    var hasPrices: Bool { suffix.isEmpty }
    /// The name printed on English cards. On Asian cards it is the English name of the Pokémon, for reference.
    let en: String
    let ja: String, tw: String, cn: String

    func name(_ language: Language) -> String {
        let own = switch language {
        case .english: en
        case .japanese: ja
        case .traditionalChinese: tw
        case .simplifiedChinese: cn
        }
        return own.isEmpty ? [ja, tw, cn, en].first { !$0.isEmpty } ?? "" : own
    }
}

/// Every card the app knows, held in memory with the lookups the matcher needs. Immutable after loading.
final class CardDatabase: Sendable {
    let sets: [CardSet]
    let cards: [Card]
    let folder: NameFolder
    /// Folded printed names per card: English cards have one, Asian cards one per language.
    let folded: [[String]]
    private let foldedEnglish: [String], foldedSets: [String]
    let byNumber: [String: [Int]]
    let byName: [String: [Int]]
    let byDex: [Int: [Int]]
    /// Upper-case set code as printed on the card, to the rows of `sets` that use it.
    let codes: [String: [Int]]

    init(sets setText: String, cards cardText: String, han: String) {
        let folder = NameFolder(han: han)
        self.folder = folder
        sets = setText.split(separator: "\n").map { line in
            let f = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            return CardSet(id: f[1], codes: f[2].split(separator: "|").map(String.init), printed: Int(f[3]) ?? 0, date: f[4], series: f[9], en: f[5], ja: f[6], tw: f[7], cn: f[8], asian: f[0] == "asia")
        }
        var cards: [Card] = [], folded: [[String]] = [], english: [String] = []
        cards.reserveCapacity(52_000); folded.reserveCapacity(52_000)
        var number: [String: [Int]] = [:], name: [String: [Int]] = [:], dex: [Int: [Int]] = [:], seen: [String: String] = [:]
        func fold(_ s: String) -> String {
            if let known = seen[s] { return known }
            let f = folder.fold(s); seen[s] = f; return f
        }
        for line in cardText.split(separator: "\n") {
            let f = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            let i = cards.count, row = Int(f[0])!
            let card = Card(index: i, set: row, local: f[1], kind: f[2], rarity: f[3], hp: Int(f[4]) ?? 0,
                            dex: f[5].split(separator: ",").compactMap { Int($0) }, type: f[10], suffix: f[11], en: f[6], ja: f[7], tw: f[8], cn: f[9])
            let names = (sets[row].asian ? [card.ja, card.tw, card.cn] : [card.en]).filter { !$0.isEmpty }.map(fold)
            cards.append(card); folded.append(names); english.append(fold(card.en))
            number[CardNumber.normal(card.local), default: []].append(i)
            for n in Set(names) where !n.isEmpty { name[n, default: []].append(i) }
            if card.dex.count == 1 { dex[card.dex[0], default: []].append(i) }
        }
        self.cards = cards; self.folded = folded; foldedEnglish = english
        foldedSets = sets.map { folder.fold($0.en + $0.ja + $0.tw + $0.cn + $0.codes.joined()) }
        byNumber = number; byName = name; byDex = dex
        var codes: [String: [Int]] = [:]
        for (i, s) in sets.enumerated() { for code in s.codes where code.count >= 2 { codes[code.uppercased(), default: []].append(i) } }
        self.codes = codes
    }

    static func bundled(_ bundle: Bundle = .main) -> CardDatabase {
        func text(_ name: String, _ ext: String) -> String {
            guard let url = bundle.url(forResource: name, withExtension: ext), let data = try? Data(contentsOf: url) else { return "" }
            return String(decoding: data, as: UTF8.self)
        }
        return CardDatabase(sets: text("sets", "txt"), cards: text("cards", "txt"), han: text("han", "txt"))
    }

    func set(of card: Card) -> CardSet { sets[card.set] }
    /// The same card always has the same key, whatever its place in the list.
    func key(_ card: Card) -> String { "\(sets[card.set].id)-\(card.local)\(card.suffix)" }

    /// How many cards a set has in one language.
    func size(ofSet id: String, language: Language) -> Int {
        guard let row = sets.firstIndex(where: { $0.id == id && $0.asian == (language != .english) }) else { return 0 }
        return cards.reduce(0) { n, c in c.set == row && !(language == .english ? c.en : language == .japanese ? c.ja : language == .traditionalChinese ? c.tw : c.cn).isEmpty ? n + 1 : n }
    }

    /// "025/165", or just the number when the set has no printed total.
    func printedNumber(_ card: Card) -> String {
        let s = sets[card.set]
        return card.local.first?.isNumber == true && s.printed > 0 ? "\(card.local)/\(String(format: "%0\(min(card.local.count, 3))d", s.printed))" : card.local
    }

    /// Search by name in any language, set name, or number, for the look-up screen.
    func search(_ query: String, limit: Int = 60) -> [Card] {
        var number: String?, total: Int?, words: [String] = []
        for part in query.split(separator: " ").map(String.init) {
            let bits = part.replacingOccurrences(of: "#", with: "").split(separator: "/").map(String.init)
            if let first = bits.first, first.contains(where: \.isNumber), first.count <= 7 {
                number = CardNumber.normal(first); total = bits.count > 1 ? Int(bits[1]) : nil
            } else { words.append(folder.fold(part)) }
        }
        words.removeAll { $0.isEmpty }
        guard number != nil || !words.isEmpty else { return [] }
        let pool = number.map { byNumber[$0] ?? [] } ?? Array(cards.indices)
        var found: [(rank: Int, card: Card)] = []
        for i in pool {
            let card = cards[i], set = sets[card.set]
            if let total, set.printed != total { continue }
            let names = folded[i] + [foldedEnglish[i]], setText = foldedSets[card.set]
            guard words.allSatisfy({ w in names.contains { $0.contains(w) } || setText.contains(w) }) else { continue }
            let first = words.first ?? ""
            found.append((names.contains(first) ? 0 : names.contains { $0.hasPrefix(first) } ? 1 : 2, card))
        }
        return found.sorted { $0.rank != $1.rank ? $0.rank < $1.rank : sets[$0.card.set].date > sets[$1.card.set].date }.prefix(limit).map(\.card)
    }
}

enum CardNumber {
    /// "025" becomes "25", "TG05" becomes "tg5", "SWSH 284" becomes "swsh284".
    static func normal(_ s: String) -> String {
        let kept = s.lowercased().unicodeScalars.filter { ("a"..."z").contains($0) || ("0"..."9").contains($0) || $0 == "?" || $0 == "!" }
        let text = String(String.UnicodeScalarView(kept)), letters = text.prefix { !$0.isNumber }
        let digits = text.dropFirst(letters.count).drop { $0 == "0" }
        return String(letters) + (digits.isEmpty && text.count > letters.count ? "0" : String(digits))
    }
}

/// Turns a printed or scanned name into a plain form, so small reading errors and script differences do not matter:
/// accents and voicing marks go, hiragana becomes katakana, small kana become full size, Traditional Chinese becomes Simplified.
struct NameFolder {
    private let han: [UInt32: UInt32]
    private static let small: [UInt32: UInt32] = pairs("ァアィイゥウェエォオッツャヤュユョヨヮワヵカヶケ")
    /// Kanji that look the same as a kana. Only applied to text that contains kana.
    private static let twins: [UInt32: UInt32] = pairs("二ニ力カ口ロ八ハ工エ夕タ卜ト千チ三ミ")

    init(han text: String) { han = Self.pairs(text) }

    private static func pairs(_ s: String) -> [UInt32: UInt32] {
        let u = s.unicodeScalars.map(\.value)
        return Dictionary(stride(from: 0, to: u.count - 1, by: 2).map { (u[$0], u[$0 + 1]) }, uniquingKeysWith: { a, _ in a })
    }

    static func isKana(_ v: UInt32) -> Bool { (0x3041...0x3096).contains(v) || (0x30A1...0x30FA).contains(v) }
    static func isHan(_ v: UInt32) -> Bool { (0x3400...0x9FFF).contains(v) }

    func fold(_ s: String) -> String {
        let scalars = s.decomposedStringWithCompatibilityMapping.unicodeScalars
        let kana = scalars.contains { Self.isKana($0.value) }
        var out = String.UnicodeScalarView()
        for u in scalars {
            var v = u.value
            switch v {
            case 0x41...0x5A: v += 0x20
            case 0x3041...0x3096: v += 0x60
            case 0x2640: v = 0x66 // female sign, f
            case 0x2642: v = 0x6D // male sign, m
            default: break
            }
            if let big = Self.small[v] { v = big }
            if kana, let twin = Self.twins[v] { v = twin } else if let simple = han[v] { v = simple }
            let keep = (0x61...0x7A).contains(v) || (0x30...0x39).contains(v) || (0x30A1...0x30FA).contains(v) || Self.isHan(v)
            if keep, let scalar = Unicode.Scalar(v) { out.append(scalar) }
        }
        return String(out)
    }
}
