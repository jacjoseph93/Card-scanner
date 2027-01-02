#if DEBUG
import SwiftUI

/// Sample content for screenshots. Launch with `-demo scan`, `ask`, `list`, `sets`, `card`, `trade`, `trade-meet` or `trade-post`. Prices here are made up. Not in the App Store build.
enum Demo {
    static let mode = UserDefaults.standard.string(forKey: "demo")

    @MainActor static func collection() -> CardCollection? {
        guard mode != nil else { return nil }
        let folder = URL.temporaryDirectory.appending(path: "demo-\(UUID().uuidString)")
        let c = CardCollection(folder: folder, defaults: UserDefaults(suiteName: "demo-\(UUID().uuidString)") ?? .standard, prices: PriceService(session: URLSession(configuration: .ephemeral)))
        c.currency = "AUD"; c.keepPrice = 5
        return c
    }

    @MainActor static func fill(_ model: ScanModel, _ collection: CardCollection) {
        guard let mode else { return }
        let samples: [(String, String, Language, Double, Int)] = [
            ("sv03.5", "056", .english, 0.4, 3), ("S8b", "025", .traditionalChinese, 3.1, 1), ("base1", "15", .english, 88, 1), ("sv08", "057", .english, 1.2, 1), ("sv03.5", "143", .english, 0.5, 2),
            ("SV4a", "115", .japanese, 0.9, 2), ("base1", "2", .english, 120, 1), ("sv03.5", "094", .english, 0.7, 1), ("SV2a", "006", .japanese, 14, 1), ("base1", "58", .english, 6.5, 4),
            ("sv03.5", "001", .english, 0.3, 1), ("SV2a", "130", .japanese, 1.1, 1), ("sv03.5", "025", .english, 0.9, 1), ("SV2a", "025", .japanese, 9.8, 1)]
        for (n, (set, number, language, price, quantity)) in samples.enumerated() {
            guard let card = model.database.cards.first(where: { model.database.set(of: $0).id == set && $0.local == number }) else { continue }
            var e = Entry(card: card, language: language, database: model.database)
            e.priced = .now; e.quantity = quantity; e.added = .now.addingTimeInterval(Double(n - samples.count))
            e.printings = [Printing(label: "Normal", amount: price, currency: "USD", source: "Sample")]
            if language == .japanese { e.printings.append(Printing(label: "Poké Ball foil", amount: price * 2.4, currency: "USD", source: "Sample")) }
            collection.add(e)
        }
        var question: ScanModel.Question?
        if mode == "ask" {
            let read = CardRead(lines: [], database: model.database)
            question = .init(options: Array(model.database.search("Pikachu 58").prefix(4)), language: .english, read: read, photo: nil)
        }
        model.demo(current: collection.entries.first?.id, question: question)
    }

    /// Trading set up part way through, with made-up people and prices.
    @MainActor static func trades(_ database: CardDatabase, _ collection: CardCollection) -> TradeBook? {
        guard let mode else { return nil }
        let prices = [140.0, 88, 42, 6.5]
        let samples = zip(database.samples(["base1-2", "base1-15", "base1-10", "base1-58"]), prices).map { card, price in var c = card; c.price = price; return c }
        let owned = collection.entries.max { (collection.value($0) ?? 0) < (collection.value($1) ?? 0) }.map { TradeCard($0) }
        let backend = PracticeBackend(samples: samples, wanted: owned, delay: .seconds(mode.hasPrefix("trade") ? 0 : 2))
        let book = TradeBook(folder: URL.temporaryDirectory.appending(path: "demo-trades-\(UUID().uuidString)"), defaults: UserDefaults(suiteName: "demo-\(UUID().uuidString)") ?? .standard, backend: backend)
        guard mode == "trade-meet" || mode == "trade-post", let owned, let first = book.open.first else { return book }
        _ = book.offer(owned, condition: .nearMint, for: first, name: "Jazka"); backend.answer(book.me); book.reload(backend.people)
        guard let deal = book.deals.first else { return book }
        _ = book.suggest(mode == "trade-post" ? .post : .meet, place: "Chapel Street library", when: .now.addingTimeInterval(172_800), for: deal)
        if mode == "trade-post" { _ = book.share(PostalAddress(name: "Jazka Sample", street: "PO Box 1", suburb: "Sampletown", state: "VIC", postcode: "0000"), in: deal) }
        backend.answer(book.me); book.reload(backend.people)
        return book
    }

    @MainActor static func path(_ trades: TradeBook) -> [TradeRoute] {
        guard let mode, mode.hasPrefix("trade-"), let deal = trades.deals.first else { return [] }
        return [.deal(deal.id)]
    }

    struct Backdrop: View {
        var body: some View {
            GeometryReader { space in
                let g = ScanView.guide(in: space.size)
                ZStack {
                    RadialGradient(colors: [Color(hex: 0x2C1A56), Theme.night], center: UnitPoint(x: 0.5, y: 0.2), startRadius: 0, endRadius: 340)
                    RoundedRectangle(cornerRadius: g.width * 0.05).fill(Color(hex: 0x1D1629)).overlay {
                        VStack(spacing: g.height * 0.04) {
                            RoundedRectangle(cornerRadius: 4).fill(LinearGradient(colors: [Color(hex: 0x6A35D6), Color(hex: 0x241148)], startPoint: .top, endPoint: .bottom)).frame(height: g.height * 0.42).padding(.top, g.height * 0.1)
                            ForEach(0..<3) { _ in RoundedRectangle(cornerRadius: 3).fill(.white.opacity(0.18)).frame(height: g.height * 0.03) }
                            Spacer()
                        }
                        .padding(g.width * 0.07)
                    }
                    .frame(width: g.width * 0.94, height: g.height * 0.94).position(x: g.midX, y: g.midY)
                }
            }
        }
    }
}
#endif
