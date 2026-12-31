#if canImport(CoreGraphics)
import CoreGraphics
#endif
import Foundation

/// One line of text found on a card. The box is 0 to 1 with the origin at the top left.
struct TextLine: Equatable {
    var text: String
    var box: CGRect
}

enum Script { case latin, kana, han }

/// What could be read off the front of a card.
struct CardRead {
    var number: String?      // normalised, "25" or "tg5"
    var printedNumber = ""   // as read, "025/165"
    var total: String?       // normalised
    var promoCode: String?   // "SV-P" on Japanese promos
    var codes: Set<String> = []
    var hp: Int?
    var dex: Int?
    var year: Int?           // latest copyright year
    var script = Script.latin
    var nameLines: [String] = []   // folded, top of the card first
    var rawName = ""

    var hasSomething: Bool { number != nil || !nameLines.isEmpty }

    init(lines: [TextLine], database: CardDatabase) {
        let lines = lines.sorted { $0.box.minY < $1.box.minY }.map { TextLine(text: $0.text.precomposedStringWithCompatibilityMapping, box: $0.box) }
        guard let top = lines.map(\.box.minY).min(), let bottom = lines.map(\.box.maxY).max(), bottom > top else { return }
        let height = bottom - top

        var kana = 0, han = 0, letters = 0
        for u in lines.flatMap({ Array($0.text.unicodeScalars) }) {
            if NameFolder.isKana(u.value) { kana += 1 } else if NameFolder.isHan(u.value) { han += 1 } else if u.properties.isAlphabetic { letters += 1 }
        }
        let all = Double(max(kana + han + letters, 1))
        if kana >= 3, Double(kana) / all > 0.08 { script = .kana } else if han >= 3, Double(han) / all > 0.08 { script = .han }

        // The collector number is the lowest thing on the card that looks like one.
        for line in lines.reversed() where number == nil {
            let t = line.text
            if let m = t.firstMatch(of: /([0-9]{1,3})\s*\/\s*((?:SV|SM|XY|BW|DPt|DP|ADV|PCG|S|M|L|T)?-?P)(?![A-Za-z0-9])/) {
                number = CardNumber.normal(String(m.1)); promoCode = String(m.2).uppercased(); printedNumber = "\(m.1)/\(m.2)"
            } else if let m = t.firstMatch(of: /((?:TG|GG|SV|RC|SL|SH|H|CC)?\s?[0-9]{1,3})\s*\/\s*((?:TG|GG|SV|RC|SL|SH|H|CC)?\s?[0-9]{1,3})/), !Self.isDate(t) {
                number = CardNumber.normal(String(m.1)); total = CardNumber.normal(String(m.2))
                printedNumber = "\(m.1)/\(m.2)".replacingOccurrences(of: " ", with: "")
            } else if let m = t.firstMatch(of: /(?:^|[^A-Za-z])((?:SWSH|HGSS|SM|XY|BW|DP)\s?[0-9]{2,3})(?![0-9\/])/), line.box.midY > top + height * 0.7 {
                number = CardNumber.normal(String(m.1)); printedNumber = String(m.1)
            } else if let m = t.firstMatch(of: /(SVP|MEP)\s*[A-Z]{2}\s*([0-9]{3})/) {
                number = CardNumber.normal(String(m.2)); promoCode = String(m.1); printedNumber = String(m.2)
            }
        }

        for line in lines {
            let t = line.text
            if hp == nil, line.box.midY < top + height * 0.3, let m = t.firstMatch(of: /(?i)HP\s*([0-9]{2,3})|([0-9]{2,3})\s*HP/) { hp = (m.1 ?? m.2).flatMap { Int($0) } }
            if line.box.midY > top + height * 0.6, t.contains("©") || t.lowercased().contains("nintendo") {
                for m in t.matches(of: /(?:19|20)[0-9]{2}/) { if let y = Int(m.output), (1995...2100).contains(y) { year = max(year ?? 0, y) } }
            }
            if dex == nil, let m = t.firstMatch(of: /(?i)N[o0]\s?[.,:]?\s*([0-9]{3,4})/) { dex = Int(m.1) }
            if line.box.midY > top + height * 0.7 {
                for token in t.split(whereSeparator: { !($0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-")) }) {
                    var code = token.uppercased()
                    if database.codes[code] == nil, let last = code.last, "FC".contains(last), code.count > 3 { code.removeLast() } // Chinese printings add a letter
                    if database.codes[code] != nil, code.contains(where: \.isNumber) || code.count == 3 { codes.insert(code) }
                }
            }
        }

        for line in lines where line.box.midY < top + height * 0.32 {
            if line.text.range(of: #"(?i)evolves|から進化|進化自|进化自|Put .* on"#, options: .regularExpression) != nil { continue }
            let bare = line.text.replacingOccurrences(of: #"(?i)\bHP\s*[0-9]*|[0-9]{2,3}\s*HP|\b(BASIC|STAGE\s*[12]?|TRAINER)\b|たね|[1一2二]\s?進化|[1一2二]阶进化|[1一2二]階進化|基礎|基础"#, with: " ", options: .regularExpression)
            let folded = database.folder.fold(bare).trimmingCharacters(in: .decimalDigits)
            guard folded.count >= 2 else { continue }
            nameLines.append(folded)
            if rawName.isEmpty { rawName = bare.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters)) }
        }
    }

    private static func isDate(_ t: String) -> Bool { t.range(of: #"(19|20)[0-9]{2}\s*/"#, options: .regularExpression) != nil }
}

struct CardMatch {
    var best: Card?
    /// True when the number and the name (or enough else) agree on one card and nothing else comes close.
    var sure: Bool
    var others: [Card]
    var language: Language
}

struct CardMatcher {
    let database: CardDatabase
    var languages = ScanLanguages.all

    /// When you have said which language you are scanning, that settles it, however little text was read.
    private func script(_ read: CardRead) -> Script {
        switch languages {
        case .all: read.script
        case .english: .latin
        case .japanese: .kana
        case .chinese: .han
        }
    }

    func match(_ read: CardRead) -> CardMatch {
        var pool = Set<Int>()
        if let n = read.number { pool.formUnion(database.byNumber[n] ?? []) }
        let named = names(in: read.nameLines)
        if read.number == nil || pool.isEmpty { for n in named { pool.formUnion(database.byName[n] ?? []) } }
        if read.number == nil, named.isEmpty, let dex = read.dex { pool.formUnion(database.byDex[dex] ?? []) }

        var scored: [(score: Double, name: Double, number: Bool, total: Bool, card: Card)] = []
        let lineChars = read.nameLines.map { Array($0.unicodeScalars) }
        for i in pool {
            let card = database.cards[i], set = database.sets[card.set]
            switch script(read) {
            case .latin: if set.asian { continue }
            case .kana: if card.ja.isEmpty { continue }
            case .han: if card.tw.isEmpty, card.cn.isEmpty { continue }
            }
            var score = 0.0
            let name = database.folded[i].map { Self.similarity($0, read.nameLines, lineChars) }.max() ?? 0
            if name > 0.6 { score += 5 * name }
            let number = read.number != nil && CardNumber.normal(card.local) == read.number
            if number { score += 4 }
            var total = false
            if number, let promo = read.promoCode { total = set.codes.contains { Self.plain($0) == Self.plain(promo) || (promo == "P" && Self.plain($0).hasSuffix("P")) } }
            if number, let t = read.total {
                let lead = t.prefix { !$0.isNumber }
                total = lead.isEmpty ? Int(t) == set.printed : CardNumber.normal(card.local).hasPrefix(lead)
            }
            if total { score += 3 } else if number, read.total != nil || read.promoCode != nil { score -= 1 }
            if set.codes.contains(where: { read.codes.contains($0.uppercased()) }) { score += 2.5 }
            if let hp = read.hp, card.hp > 0 { score += hp == card.hp ? 1.2 : -0.4 }
            if let dex = read.dex, !card.dex.isEmpty { score += card.dex.contains(dex) ? 1.5 : -1 }
            if let year = read.year, let released = Int(set.date.prefix(4)) {
                let apart = abs(released - year)
                score += apart == 0 ? 0.6 : apart == 1 ? 0.4 : apart > 3 ? -0.8 : 0
            }
            if name > 0.6 || (number && total) { scored.append((score, name, number, total, card)) }
        }
        // Cards printed without a number are old ones, so then the oldest sets come first.
        let oldestFirst = read.number == nil
        scored.sort { a, b in
            if a.score != b.score { return a.score > b.score }
            let first = database.sets[a.card.set].date, second = database.sets[b.card.set].date
            return oldestFirst ? first < second : first > second
        }

        guard let first = scored.first, first.score >= 4.5 else {
            return CardMatch(best: nil, sure: false, others: scored.prefix(8).map(\.card), language: language(nil, read))
        }
        let gap = first.score - (scored.dropFirst().first?.score ?? 0)
        let sure = first.number && gap >= 0.9 && (first.name > 0.72 || (first.total && first.score >= 9))
        return CardMatch(best: first.card, sure: sure, others: scored.dropFirst().prefix(8).filter { first.score - $0.score < 4 }.map(\.card), language: language(first.card, read))
    }

    private func language(_ card: Card?, _ read: CardRead) -> Language {
        switch script(read) {
        case .latin: .english
        case .kana: .japanese
        case .han: (card?.tw.isEmpty ?? false) ? .simplifiedChinese : .traditionalChinese
        }
    }

    private static func plain(_ s: String) -> String { s.uppercased().filter { $0.isLetter || $0.isNumber } }

    /// Every known card name that appears inside the lines, longest first.
    private func names(in lines: [String]) -> [String] {
        var found = Set<String>()
        for line in lines.prefix(8) {
            let c = Array(line), least = line.utf8.count == c.count ? 3 : 2
            guard c.count >= least else { continue }
            for start in 0...(c.count - least) {
                for end in stride(from: min(c.count, start + 26), through: start + least, by: -1) {
                    let part = String(c[start..<end])
                    if database.byName[part] != nil { found.insert(part); break }
                }
            }
        }
        let sorted = found.sorted { $0.count > $1.count }
        // "mewtwo" also contains "mew": keep only names that are not part of a longer one.
        return sorted.filter { n in !sorted.contains { $0.count > n.count && $0.contains(n) } }
    }

    static func similarity(_ name: String, _ lines: [String], _ chars: [[Unicode.Scalar]]) -> Double {
        let n = Array(name.unicodeScalars); guard !n.isEmpty else { return 0 }
        let ascii = name.utf8.count == n.count, least = ascii ? 3 : 2
        var best = 0.0
        for (line, c) in zip(lines, chars) {
            if line == name { return 1 }
            if n.count >= least, c.count > n.count, line.contains(name) { best = max(best, 0.92) }
            else if c.count >= least, c.count < n.count, name.contains(line) { best = max(best, 0.7 + 0.2 * Double(c.count) / Double(n.count)) }
            else if abs(c.count - n.count) <= 3 { best = max(best, 0.95 * (1 - Double(distance(n, c)) / Double(max(n.count, c.count)))) }
        }
        return best
    }

    private static func distance(_ a: [Unicode.Scalar], _ b: [Unicode.Scalar]) -> Int {
        var row = Array(0...b.count)
        for i in 1...max(a.count, 1) where i <= a.count {
            var last = row[0]; row[0] = i
            for j in stride(from: 1, through: b.count, by: 1) {
                let up = row[j]
                row[j] = min(up + 1, row[j - 1] + 1, last + (a[i - 1] == b[j - 1] ? 0 : 1)); last = up
            }
        }
        return row[b.count]
    }
}
