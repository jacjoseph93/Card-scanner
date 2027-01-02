import Foundation

/// A card as it appears in a trade: a snapshot, so it still reads properly on someone else's phone.
struct TradeCard: Codable, Hashable {
    var entryID: String          // the card's id in a collection, "ja:SV2a-025"
    var language: Language
    var name: String, english: String, number: String, setName: String, type: String, rarity: String
    var price: Double?
    var currency = "USD"

    init(_ e: Entry) {
        entryID = e.id; language = e.language; name = e.name; english = e.english; number = e.number; setName = e.setName; type = e.type; rarity = e.rarity
        price = e.printing?.amount; currency = e.printing?.currency ?? "USD"
    }

    var title: String { english.isEmpty ? name : english }

    /// For drawing a cover. Only your own cards may use your own photos, so anyone else's gets a different id.
    func entry(mine: Bool) -> Entry {
        var e = Entry(unlisted: name, english: english, number: number, language: language)
        e.id = mine ? entryID : "trade:" + entryID; e.setName = setName; e.type = type; e.rarity = rarity
        if let price { e.printings = [Printing(label: "", amount: price, currency: currency, source: "")] }
        return e
    }
}

enum CardCondition: String, Codable, CaseIterable {
    case nearMint, lightlyPlayed, moderatelyPlayed, heavilyPlayed, damaged
    var label: String {
        switch self {
        case .nearMint: "Near mint"
        case .lightlyPlayed: "Lightly played"
        case .moderatelyPlayed: "Moderately played"
        case .heavilyPlayed: "Heavily played"
        case .damaged: "Damaged"
        }
    }
}

struct TradePost: Codable, Identifiable, Hashable {
    var id = TradeRules.newID()
    var posted = Date.now
    var have: TradeCard
    var condition: CardCondition
    var want: TradeCard?         // nil means open to any offer
    var picked: String?          // the offer that was accepted
    var declined: [String] = []
    var received: Date?
}

struct TradeOffer: Codable, Identifiable, Hashable {
    var id = TradeRules.newID()
    var made = Date.now
    var to: String, post: String
    var card: TradeCard
    var condition: CardCondition
    var received: Date?
}

struct SwapPlan: Codable, Hashable {
    enum How: String, Codable { case meet, post }
    var how: How
    var place = ""
    var when: Date?
    var made: Date
}

struct TradeMessage: Codable, Hashable { var text: String; var sent: Date }

struct PostalAddress: Codable, Hashable {
    var name = "", street = "", suburb = "", state = "", postcode = ""
    var isComplete: Bool { [name, street, suburb, postcode].allSatisfy { !$0.trimmingCharacters(in: .whitespaces).isEmpty } }
    var lines: [String] { [name, street, [suburb, state, postcode].filter { !$0.isEmpty }.joined(separator: " ").uppercased()] }
}

/// One person's side of organising a matched swap. Only the two matched people may ever see it.
struct SwapTalk: Codable, Hashable {
    var plan: SwapPlan?
    var agreed: Date?            // the `made` date of the plan this person said yes to
    var messages: [TradeMessage] = []
    var address: PostalAddress?
    var tracking = ""
}

/// Everything one person has put into trading. People only ever change their own.
struct Trader: Codable, Identifiable, Hashable {
    var id: String
    var name = ""
    var swaps = 0
    var posts: [TradePost] = []
    var offers: [TradeOffer] = []
    var talks: [String: SwapTalk] = [:]   // by offer
}

enum TradeRules {
    static let mostPosts = 20, mostOffers = 30

    static func newID() -> String { String(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(12)).lowercased() }

    /// A trading name with letters, numbers and spaces only. Long numbers are dropped, so nobody posts a phone number by mistake.
    static func cleanName(_ raw: String) -> String {
        let kept = String(raw.filter { $0.isLetter || $0.isNumber || $0 == " " || $0 == "-" || $0 == "_" }).replacingOccurrences(of: "[0-9]{5,}", with: "", options: .regularExpression)
        return String(kept.split(separator: " ").joined(separator: " ").prefix(20))
    }

    /// Why a meeting place will not do, or nil when it is fine.
    static func problem(place raw: String, when: Date, now: Date = .now) -> String? {
        let place = raw.trimmingCharacters(in: .whitespaces)
        if place.count < 3 { return "Add a place to meet first." }
        if place.range(of: #"(?i)\b(my|your|ur|his|her|their) (place|house|home|flat|unit|apartment)\b|^home$"#, options: .regularExpression) != nil { return "Pick a public place instead of someone’s home." }
        if when <= now { return "That time has already passed. Pick a later one." }
        return nil
    }

    /// A swap never needs money or codes, so messages that mention them get a warning.
    static func looksRisky(_ text: String) -> Bool {
        text.range(of: #"(?i)\b(pay ?id|paypal|bank|bsb|deposit|gift ?card|transfer|crypto|verification|code|cash|wire)\b"#, options: .regularExpression) != nil
    }

    /// Letters and numbers only, or nil when it is too short to be a tracking number.
    static func tracking(_ raw: String) -> String? {
        let n = raw.uppercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber) }
        return (6...40).contains(n.count) ? n : nil
    }

    enum Balance: Equatable { case unknown, even, ahead(Double), behind(Double, unfair: Bool) }

    /// What you gain against what you give, both in the same currency.
    static func balance(gain: Double?, give: Double?) -> Balance {
        guard let gain, let give, gain > 0, give > 0 else { return .unknown }
        let gap = gain - give, big = max(gain, give)
        if abs(gap) <= big * 0.15 { return .even }
        return gap > 0 ? .ahead(gap) : .behind(-gap, unfair: -gap > big * 0.3)
    }
}
