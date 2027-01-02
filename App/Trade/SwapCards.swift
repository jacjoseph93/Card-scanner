import Foundation

extension CardDatabase {
    /// The real card behind a trade, found by the id it was offered with.
    func entry(for card: TradeCard) -> Entry {
        let key = card.entryID.split(separator: ":", maxSplits: 1).last.map(String.init) ?? "", asian = card.language != .english
        guard let found = cards.first(where: { set(of: $0).asian == asian && self.key($0) == key }) else { return card.entry(mine: true) }
        return Entry(card: found, language: card.language, database: self)
    }

    /// The first few cards you would recognise, for the practice traders to offer.
    func samples(_ keys: [String]) -> [TradeCard] {
        keys.compactMap { key in cards.first { !set(of: $0).asian && self.key($0) == key }.map { TradeCard(Entry(card: $0, language: .english, database: self)) } }
    }
}

extension CardCollection {
    /// Takes out the card you gave away and puts in the one you got. Returns true when your last copy has gone.
    @discardableResult
    func swap(give: TradeCard, get: Entry) -> Bool {
        if let old = self[get.id] { setQuantity(old.quantity + 1, for: get.id) } else { add(get) }
        guard let had = self[give.entryID] else { return true }
        setQuantity(had.quantity - 1, for: had.id)
        return self[give.entryID] == nil
    }
}
