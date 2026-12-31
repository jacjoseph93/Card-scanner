import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// One version of a card (normal, reverse holo, first edition...) and what it sells for ungraded.
struct Printing: Codable, Hashable {
    var label: String
    var amount: Double
    var currency: String   // "USD" from TCGplayer, "EUR" from Cardmarket
    var source: String
}

enum PriceError: Error { case notListed, offline }

/// Looks up ungraded market prices from TCGdex, a free open service that republishes TCGplayer and Cardmarket figures.
struct PriceService {
    var session = URLSession.shared

    /// Asian printings share one record, but it is not always filed under every language, so Chinese falls back to Japanese.
    func printings(id: String, language: Language) async throws -> [Printing] {
        do { return try await fetch(id: id, language: language) }
        catch PriceError.notListed where language == .traditionalChinese || language == .simplifiedChinese { return try await fetch(id: id, language: .japanese) }
    }

    private func fetch(id: String, language: Language) async throws -> [Printing] {
        guard let path = id.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: "-._"))),
              let url = URL(string: "https://api.tcgdex.net/v2/\(language.rawValue)/cards/\(path)") else { throw PriceError.notListed }
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let data: Data, response: URLResponse
        do { (data, response) = try await session.data(for: request) } catch { throw PriceError.offline }
        switch (response as? HTTPURLResponse)?.statusCode ?? 0 {
        case 200: return Self.parse(data)
        case 404: throw PriceError.notListed
        default: throw PriceError.offline
        }
    }

    static func parse(_ data: Data) -> [Printing] {
        guard let card = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [] }
        let root = card["pricing"] as? [String: Any]
        let variants = (card["variants_detailed"] as? [[String: Any]] ?? []).filter { ($0["size"] as? String)?.lowercased() != "jumbo" }
        var out: [Printing] = [], seen = Set<String>()

        func addPlayer(_ pricing: Any?, foil: String?) {
            guard let table = pricing as? [String: Any] else { return }
            for key in table.keys.sorted(by: { order($0) < order($1) }) {
                guard let row = table[key] as? [String: Any], let price = number(row["marketPrice"]) ?? number(row["midPrice"]) else { continue }
                let product = (row["productId"] as? NSNumber)?.stringValue ?? "?"
                guard seen.insert("t\(product)\(key)").inserted else { continue }
                out.append(Printing(label: foil ?? playerLabel(key), amount: price, currency: "USD", source: "TCGplayer"))
            }
        }
        addPlayer(root?["tcgplayer"], foil: nil)
        for v in variants { addPlayer((v["pricing"] as? [String: Any])?["tcgplayer"], foil: special(v)) }
        if !out.isEmpty { return unique(out) }

        func addMarket(_ pricing: Any?, label: String, holo: Bool) {
            guard let row = pricing as? [String: Any] else { return }
            let product = (row["idProduct"] as? NSNumber)?.stringValue ?? "?"
            let again = seen.contains("m\(product)")
            guard let price = holo && again ? market(row, "-holo") : market(row, "") ?? market(row, "-holo") else { return }
            guard seen.insert(again ? "m\(product)h" : "m\(product)").inserted else { return }
            out.append(Printing(label: label, amount: price, currency: "EUR", source: "Cardmarket"))
        }
        for v in variants {
            let type = (v["type"] as? String ?? "normal").lowercased()
            addMarket((v["pricing"] as? [String: Any])?["cardmarket"], label: special(v) ?? (type == "reverse" ? "Reverse holo" : type == "holo" ? "Holo" : "Normal"), holo: type != "normal")
        }
        if out.isEmpty { addMarket(root?["cardmarket"], label: "Normal", holo: false) }
        return unique(out)
    }

    /// The trend price, unless it has run far away from the month's average on thin sales.
    private static func market(_ row: [String: Any], _ suffix: String) -> Double? {
        let trend = number(row["trend" + suffix]), month = number(row["avg30" + suffix])
        if let trend, let month, trend > month * 5 { return month }
        return trend ?? month ?? number(row["avg7" + suffix]) ?? number(row["avg" + suffix])
    }

    private static func number(_ v: Any?) -> Double? { (v as? NSNumber).map(\.doubleValue).flatMap { $0 > 0 ? $0 : nil } }

    private static func special(_ v: [String: Any]) -> String? {
        let stamps = v["stamp"] as? [String] ?? []
        if stamps.contains(where: { $0.lowercased().contains("1st") }) { return (v["type"] as? String)?.lowercased() == "holo" ? "1st edition holo" : "1st edition" }
        if let foil = v["foil"] as? String, !foil.isEmpty {
            let nice = ["pokeball": "Poké Ball", "greatball": "Great Ball", "ultraball": "Ultra Ball", "masterball": "Master Ball", "loveball": "Love Ball", "friendball": "Friend Ball", "quickball": "Quick Ball", "duskball": "Dusk Ball", "team-rocket": "Team Rocket"]
            return (nice[foil.lowercased()] ?? foil.replacingOccurrences(of: "-", with: " ").capitalized) + " foil"
        }
        return stamps.isEmpty ? nil : "Stamped"
    }

    private static let playerOrder = ["normal", "unlimited", "holofoil", "unlimited-holofoil", "reverse-holofoil", "1st-edition", "1st-edition-normal", "1st-edition-holofoil"]
    private static func order(_ key: String) -> Int { playerOrder.firstIndex(of: key) ?? 99 }
    private static func playerLabel(_ key: String) -> String {
        ["normal": "Normal", "unlimited": "Unlimited", "holofoil": "Holo", "unlimited-holofoil": "Unlimited holo", "reverse-holofoil": "Reverse holo",
         "1st-edition": "1st edition", "1st-edition-normal": "1st edition", "1st-edition-holofoil": "1st edition holo"][key]
            ?? key.replacingOccurrences(of: "-", with: " ").capitalized
    }

    private static func unique(_ list: [Printing]) -> [Printing] {
        var labels = Set<String>()
        return list.filter { labels.insert($0.label).inserted }
    }
}

/// Daily exchange rates from the European Central Bank, through frankfurter.dev. Falls back to rough figures when offline.
struct ExchangeRates: Codable {
    static let currencies = ["AUD", "NZD", "USD", "CAD", "GBP", "EUR", "JPY", "HKD", "SGD"]
    var perDollar: [String: Double] = ["AUD": 1.5, "NZD": 1.7, "USD": 1, "CAD": 1.37, "GBP": 0.75, "EUR": 0.86, "JPY": 150, "HKD": 7.8, "SGD": 1.3]
    var updated: Date?

    var isFresh: Bool { updated.map { Date.now.timeIntervalSince($0) < 86_400 } ?? false }

    func convert(_ amount: Double, from: String, to: String) -> Double {
        guard from != to, let a = perDollar[from], let b = perDollar[to], a > 0 else { return amount }
        return amount / a * b
    }

    static func latest(session: URLSession = .shared) async -> ExchangeRates? {
        let wanted = currencies.filter { $0 != "USD" }.joined(separator: ",")
        guard let url = URL(string: "https://api.frankfurter.dev/v1/latest?base=USD&symbols=\(wanted)"),
              let (data, _) = try? await session.data(from: url),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let rates = json["rates"] as? [String: Double], rates.count >= 5 else { return nil }
        var fresh = ExchangeRates(); fresh.perDollar.merge(rates) { _, new in new }; fresh.updated = .now
        return fresh
    }
}
