import SwiftUI

struct QuantityStepper: View {
    let entry: Entry
    @Environment(CardCollection.self) private var collection

    var body: some View {
        HStack(spacing: 0) {
            button("minus", "One fewer") { collection.setQuantity(entry.quantity - 1, for: entry.id) }
            Text("\(entry.quantity)").font(.headline.monospacedDigit()).frame(minWidth: 26).accessibilityLabel("\(entry.quantity) owned")
            button("plus", "One more") { collection.setQuantity(entry.quantity + 1, for: entry.id) }
        }
        .glossy(Theme.raised)
    }

    private func button(_ symbol: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol).font(.body.weight(.semibold)).frame(width: 44, height: 44).contentShape(.rect) }
            .buttonStyle(.plain).accessibilityLabel(label)
    }
}

/// The price, or why there is none.
struct PriceText: View {
    let entry: Entry
    var size: CGFloat = 24
    @Environment(CardCollection.self) private var collection

    var body: some View {
        if let value = collection.value(entry) {
            Text(collection.money(value)).font(.system(size: size, weight: .bold).monospacedDigit()).foregroundStyle(size >= 24 ? AnyShapeStyle(Theme.chrome) : AnyShapeStyle(Theme.ink)).lineLimit(1)
        } else if collection.priceStates[entry.id] == .looking {
            ProgressView().tint(Theme.lilac).accessibilityLabel("Finding price")
        } else {
            Text(collection.priceStates[entry.id] == .offline ? "Offline" : "No price").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.soft)
        }
    }
}

/// Says in one line whether a card is worth keeping aside.
struct KeepBanner: View {
    let entry: Entry
    @Environment(CardCollection.self) private var collection

    var body: some View {
        if collection.isKeeper(entry) {
            banner(entry.looksBasic ? "Looks basic, but keep this one" : "Keep this one", "star.fill", Theme.shine)
        } else if let other = collection.hiddenKeeper(entry), let value = collection.value(other) {
            banner("Check the finish: \(other.label) sells for \(collection.money(value))", "eye.fill", Color(hex: 0x2A1D45))
        }
    }

    private func banner<Fill: ShapeStyle>(_ text: String, _ symbol: String, _ fill: Fill) -> some View {
        Label(text, systemImage: symbol).font(.subheadline.weight(.bold)).foregroundStyle(.white).frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14).padding(.vertical, 11).glossy(fill)
    }
}

/// Lets you say which version of the card you have.
struct PrintingPicker: View {
    let entry: Entry
    @Environment(CardCollection.self) private var collection

    var body: some View {
        if entry.printings.count > 1 {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Array(entry.printings.enumerated()), id: \.offset) { i, p in
                        let on = i == entry.chosen
                        Button { collection.choosePrinting(i, for: entry.id) } label: {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(p.label).font(.footnote.weight(on ? .bold : .medium))
                                Text(collection.money(collection.value(p) ?? 0)).font(.footnote.monospacedDigit())
                            }
                            .padding(.horizontal, 13).frame(minHeight: 46).glossy(Theme.raised)
                            .overlay { if on { RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.purple, lineWidth: 2.5) } }.contentShape(.rect)
                        }
                        .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
            }
        }
    }
}

/// A cover with its name, set and price under it, for grids and shelves.
struct CoverCell: View {
    let entry: Entry
    let width: CGFloat
    var note: String?
    @Environment(CardCollection.self) private var collection

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Cover(entry: entry, width: width).overlay(alignment: .topTrailing) { badges.padding(7) }.padding(.bottom, 7)
            Text(collection.title(entry)).font(.subheadline.weight(.semibold))
            Text(note ?? entry.setName).font(.footnote).foregroundStyle(Theme.soft)
            Text(price).font(.footnote.monospacedDigit()).foregroundStyle(Theme.soft)
        }
        .lineLimit(1).frame(width: width, alignment: .leading).contentShape(.rect).accessibilityElement(children: .combine)
    }

    private var price: String { collection.value(entry).map { collection.money($0 * Double(entry.quantity)) } ?? "No price" }

    private var badges: some View {
        HStack(spacing: 4) {
            if entry.quantity > 1 { Text("×\(entry.quantity)").font(.caption.bold()).padding(.horizontal, 7).frame(minWidth: 24, minHeight: 24).background(.black.opacity(0.72), in: .capsule) }
            if collection.isKeeper(entry) { Image(systemName: "star.fill").font(.caption2.bold()).frame(width: 24, height: 24).glossy(Theme.shine, radius: 12).accessibilityLabel("Worth keeping") }
        }
        .foregroundStyle(.white)
    }
}

/// A card from the database, for search results and "which one is it".
struct CardRow: View {
    let card: Card
    let language: Language
    let database: CardDatabase

    var body: some View {
        let set = database.set(of: card), shown: Language = set.asian ? (language == .english ? .japanese : language) : .english, name = card.name(shown)
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 1) {
                Text(set.asian && !card.en.isEmpty && card.en != name ? "\(name) (\(card.en))" : name).font(.body.weight(.semibold))
                Text([set.name(shown), String(set.date.prefix(4))].filter { !$0.isEmpty }.joined(separator: ", ")).font(.footnote).foregroundStyle(Theme.soft)
            }
            Spacer()
            Text(database.printedNumber(card)).font(.subheadline.monospacedDigit().weight(.semibold))
        }
        .multilineTextAlignment(.leading).contentShape(.rect).accessibilityElement(children: .combine)
    }
}

/// Everything known about one of your cards. Shown under the cover in the viewer.
struct CardInfo: View {
    let entry: Entry
    let removed: () -> Void
    @Environment(CardCollection.self) private var collection
    @Environment(TradeBook.self) private var trades: TradeBook?
    @Environment(\.dismiss) private var dismiss
    @State private var confirming = false

    private static let ebay = ["AUD": "com.au", "GBP": "co.uk", "CAD": "ca", "EUR": "de", "HKD": "com.hk", "SGD": "com.sg"]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                PriceText(entry: entry, size: 42)
                Text(note).font(.footnote).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
            }
            KeepBanner(entry: entry)
            PrintingPicker(entry: entry)
            HStack(spacing: 10) {
                QuantityStepper(entry: entry)
                if entry.hasPrices { Button("Update price") { collection.updatePrice(entry.id, force: true) }.buttonStyle(RaisedButton()) }
            }
            if let trades { Button { trades.starting = entry.id; dismiss() } label: { Label("Trade this card", systemImage: "arrow.left.arrow.right") }.buttonStyle(RaisedButton()) }
            Divider().overlay(Theme.line)
            LazyVGrid(columns: [GridItem(.flexible(), alignment: .topLeading), GridItem(.flexible(), alignment: .topLeading)], alignment: .leading, spacing: 14) {
                ForEach(facts, id: \.0) { fact in
                    VStack(alignment: .leading, spacing: 1) { Text(fact.0).font(.footnote).foregroundStyle(Theme.soft); Text(fact.1).font(.body.weight(.semibold)) }.accessibilityElement(children: .combine)
                }
            }
            if let url = soldLink { Link(destination: url) { Label("See what it sold for on eBay", systemImage: "arrow.up.right") }.font(.body.weight(.semibold)).foregroundStyle(Theme.lilac).frame(minHeight: 44) }
            Button("Remove from my cards", role: .destructive) { confirming = true }.frame(minHeight: 44)
        }
        .padding(18).frame(maxWidth: .infinity, alignment: .leading).glossy(Theme.panel, radius: 28)
        .confirmationDialog("Remove \(collection.title(entry))?", isPresented: $confirming, titleVisibility: .visible) {
            Button("Remove", role: .destructive) { removed(); collection.remove(entry.id) }
        }
    }

    private var facts: [(String, String)] {
        [("Set", entry.setName), ("Series", entry.series), ("Number", entry.number), ("Rarity", entry.rarity), ("Released", String(entry.released.prefix(4))), ("Language", entry.language.label), ("Printed name", entry.english.isEmpty ? "" : entry.name)].filter { !$0.1.isEmpty }
    }

    private var note: String {
        guard let p = entry.printing else {
            return entry.hasPrices ? "No market price is listed for this exact card." : "This card is not in the price list yet. Check what it sold for on eBay."
        }
        let when = entry.priced.map { ", checked \($0.formatted(.relative(presentation: .named)))" } ?? ""
        let chinese = (entry.language == .traditionalChinese || entry.language == .simplifiedChinese) && p.source == "Cardmarket" ? " Based on Asian printings together, so a Chinese copy can sell for less." : ""
        return "\(p.label), ungraded. \(p.source) market price\(when).\(chinese)"
    }

    private var soldLink: URL? {
        var c = URLComponents(string: "https://www.ebay.\(Self.ebay[collection.currency] ?? "com")/sch/i.html")
        let words = ["Pokemon", entry.english.isEmpty ? entry.name : entry.english, entry.number, entry.language == .english ? "" : entry.language == .japanese ? "Japanese" : "Chinese"]
        c?.queryItems = [URLQueryItem(name: "_nkw", value: words.filter { !$0.isEmpty }.joined(separator: " ")), URLQueryItem(name: "LH_Sold", value: "1"), URLQueryItem(name: "LH_Complete", value: "1")]
        return c?.url
    }
}
