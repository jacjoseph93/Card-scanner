#if DEBUG
import SwiftUI

/// Sample content for screenshots. Launch with `-demo scan`, `ask`, `list` or `detail`. Prices here are made up. Not in the App Store build.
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
            ("sv03.5", "056", .english, 0.4, 3), ("S8b", "025", .traditionalChinese, 3.1, 1), ("sv08", "057", .english, 1.2, 1), ("SV4a", "115", .japanese, 0.9, 2), ("SV2a", "025", .japanese, 9.8, 1)]
        for (set, number, language, price, quantity) in samples {
            guard let card = model.database.cards.first(where: { model.database.set(of: $0).id == set && $0.local == number }) else { continue }
            var e = Entry(card: card, language: language, database: model.database)
            e.priced = .now; e.quantity = quantity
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

    struct Backdrop: View {
        var body: some View {
            GeometryReader { space in
                let g = ScanView.guide(in: space.size)
                ZStack {
                    LinearGradient(colors: [Color(hex: 0x6B5A46), Color(hex: 0x3D3227)], startPoint: .top, endPoint: .bottom)
                    RoundedRectangle(cornerRadius: g.width * 0.05).fill(Theme.yellow).overlay {
                        VStack(spacing: g.height * 0.04) {
                            RoundedRectangle(cornerRadius: 4).fill(LinearGradient(colors: [Color(hex: 0x2F7F9A), Color(hex: 0x123C50)], startPoint: .top, endPoint: .bottom)).frame(height: g.height * 0.42).padding(.top, g.height * 0.1)
                            ForEach(0..<3) { _ in RoundedRectangle(cornerRadius: 3).fill(Theme.dark.opacity(0.25)).frame(height: g.height * 0.03) }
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
