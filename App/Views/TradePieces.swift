import SwiftUI

extension CardCollection {
    /// What a card in a trade is worth, in your currency.
    func value(_ card: TradeCard) -> Double? { card.price.map { rates.convert($0, from: card.currency, to: currency) } }
}

extension View {
    func tradePanel() -> some View { padding(16).frame(maxWidth: .infinity, alignment: .leading).glossy(Theme.panel, radius: 22) }
}

/// A pushed page in the Trade tab, lit from behind like the set pages.
struct TradePage<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView { VStack(alignment: .leading, spacing: 16) { content }.padding(16).padding(.bottom, 24) }
            .scrollDismissesKeyboard(.interactively)
            .background { RadialGradient(colors: [Theme.purple.opacity(0.4), .clear], center: UnitPoint(x: 0.5, y: 0.18), startRadius: 0, endRadius: 320).background(.black).ignoresSafeArea() }
            .navigationTitle(title).navigationBarTitleDisplayMode(.inline).toolbarBackground(.hidden, for: .navigationBar)
    }
}

struct TradeField: View {
    let title: String
    @Binding var text: String
    init(_ title: String, text: Binding<String>) { self.title = title; _text = text }
    var body: some View { TextField(title, text: $text, prompt: Text(title).foregroundStyle(Theme.soft)).padding(.horizontal, 14).frame(minHeight: 48).glossy(Theme.night) }
}

/// The two cards in a trade, side by side.
struct SwapPair: View {
    let give: TradeCard?, get: TradeCard?
    var giveTitle = "You give", getTitle = "You get"
    var giveMine = false
    @Environment(CardCollection.self) private var collection

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            side(give, giveTitle, mine: giveMine)
            Image(systemName: "arrow.left.arrow.right").font(.title3.bold()).foregroundStyle(Theme.chrome).padding(.top, 104).accessibilityHidden(true)
            side(get, getTitle, mine: false)
        }
        .frame(maxWidth: .infinity)
    }

    private func side(_ card: TradeCard?, _ title: String, mine: Bool) -> some View {
        VStack(spacing: 5) {
            Text(title).font(.footnote.weight(.semibold)).foregroundStyle(Theme.soft)
            if let card {
                Cover(entry: card.entry(mine: mine), width: 124)
                Text(card.title).font(.subheadline.weight(.semibold)).lineLimit(2)
                Text([card.setName, card.number].filter { !$0.isEmpty }.joined(separator: ", ")).font(.caption).foregroundStyle(Theme.soft).lineLimit(2)
                if let value = collection.value(card) { Text(collection.money(value)).font(.subheadline.bold().monospacedDigit()).foregroundStyle(Theme.lilac) }
            } else { AnyCard(width: 124); Text("Any offer").font(.subheadline.weight(.semibold)) }
        }
        .multilineTextAlignment(.center).frame(maxWidth: .infinity).accessibilityElement(children: .combine)
    }
}

/// An empty place for a card that has not been picked.
struct AnyCard: View {
    let width: CGFloat
    var body: some View {
        RoundedRectangle(cornerRadius: width * 0.05).fill(Color(hex: 0x15111D)).frame(width: width, height: width * 88 / 63)
            .overlay { RoundedRectangle(cornerRadius: width * 0.05).strokeBorder(Theme.lilac.opacity(0.5), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])) }
            .overlay { Image(systemName: "questionmark").font(.system(size: width * 0.3, weight: .bold)).foregroundStyle(Theme.chrome) }.accessibilityHidden(true)
    }
}

/// A trade in a list.
struct TradeRow: View {
    let give: TradeCard, get: TradeCard?
    let mine: Bool
    let title: String, note: String, tag: String
    let bright: Bool

    var body: some View {
        HStack(spacing: 12) {
            Cover(entry: give.entry(mine: mine), width: 62)
            Image(systemName: "arrow.left.arrow.right").font(.footnote.bold()).foregroundStyle(Theme.chrome).accessibilityHidden(true)
            if let get { Cover(entry: get.entry(mine: false), width: 62) } else { AnyCard(width: 62) }
            VStack(alignment: .leading, spacing: 3) {
                if !tag.isEmpty { Text(tag).font(.caption.weight(.bold)).foregroundStyle(.white).padding(.horizontal, 9).padding(.vertical, 4).glossy(bright ? Theme.shine : Theme.raised, radius: 11) }
                Text("\(give.title) for \(get?.title ?? "any offer")").font(.subheadline.weight(.semibold)).lineLimit(3)
                Text(title).font(.footnote).foregroundStyle(Theme.lilac)
                Text(note).font(.footnote).foregroundStyle(Theme.soft)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .multilineTextAlignment(.leading).padding(14).glossy(Theme.panel, radius: 22).contentShape(.rect).accessibilityElement(children: .combine)
    }
}

/// One card with its set and price.
struct CardLine: View {
    let card: TradeCard
    let mine: Bool
    @Environment(CardCollection.self) private var collection

    var body: some View {
        HStack(spacing: 12) {
            Cover(entry: card.entry(mine: mine), width: 52)
            VStack(alignment: .leading, spacing: 2) {
                Text(card.title).font(.body.weight(.semibold))
                Text([card.setName, card.number].filter { !$0.isEmpty }.joined(separator: ", ")).font(.footnote).foregroundStyle(Theme.soft)
                Text(collection.value(card).map { collection.money($0) } ?? "No price").font(.footnote.monospacedDigit()).foregroundStyle(Theme.soft)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct BalanceLine: View {
    let gain: TradeCard, give: TradeCard
    @Environment(CardCollection.self) private var collection

    var body: some View {
        switch TradeRules.balance(gain: collection.value(gain), give: collection.value(give)) {
        case .unknown: line("No price for one of these yet", "questionmark.circle.fill", Theme.soft)
        case .even: line("About even", "checkmark.circle.fill", Theme.lilac)
        case .ahead(let gap): line("You’d be about \(collection.money(gap)) ahead", "arrow.up.circle.fill", Theme.lilac)
        case .behind(let gap, let unfair): line("You’d be giving about \(collection.money(gap)) more", unfair ? "exclamationmark.triangle.fill" : "arrow.down.circle.fill", Color(hex: 0xFFCB2E))
        }
    }

    private func line(_ text: String, _ symbol: String, _ color: Color) -> some View { Label(text, systemImage: symbol).font(.subheadline.weight(.semibold)).foregroundStyle(color) }
}

struct ConditionPicker: View {
    @Binding var condition: CardCondition
    var body: some View {
        HStack {
            Text("Condition").font(.subheadline)
            Spacer()
            Menu { Picker("Condition", selection: $condition) { ForEach(CardCondition.allCases, id: \.self) { Text($0.label) } } } label: {
                Text("\(condition.label) \(Image(systemName: "chevron.down"))").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink).padding(.horizontal, 14).frame(minHeight: 44).glossy(Theme.raised)
            }
        }
    }
}

/// Asked once, the first time you trade.
struct NameField: View {
    @Binding var name: String
    @Environment(TradeBook.self) private var book
    var body: some View {
        if book.me.name.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("Your trading name").font(.title3.bold())
                TradeField("Trading name", text: $name).autocorrectionDisabled()
                Text("This is all other people see. Leave out your full name.").font(.footnote).foregroundStyle(Theme.soft)
            }
            .tradePanel()
        }
    }
}

struct Problem: View {
    @Environment(TradeBook.self) private var book
    var body: some View {
        if let problem = book.problem { Label(problem, systemImage: "exclamationmark.circle.fill").font(.subheadline.weight(.semibold)).foregroundStyle(Color(hex: 0xFFCB2E)).frame(maxWidth: .infinity, alignment: .leading) }
    }
}

struct SafetyNote: View {
    private let tips = ["Meet somewhere busy and public in the daytime, and tell someone where you’ll be.", "It’s card for card. If anyone asks for money, bank details or a code, call it off.", "Under 18? Bring a parent or another adult you trust."]
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Stay safe").font(.headline)
            ForEach(tips, id: \.self) { Label($0, systemImage: "checkmark.shield.fill").font(.footnote).foregroundStyle(Theme.soft) }
        }
        .tradePanel()
    }
}

/// Pick one of your own cards.
struct OwnCardPicker: View {
    let choose: (Entry) -> Void
    @Environment(CardCollection.self) private var collection
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""

    private var shown: [Entry] {
        let words = text.folded.split(separator: " ").map(String.init)
        return collection.entries.filter { e in let all = [e.name, e.english, e.setName, e.number].joined(separator: " ").folded; return words.allSatisfy { all.contains($0) } }
    }

    var body: some View {
        NavigationStack {
            List(shown) { e in
                Button { choose(e); dismiss() } label: { CardLine(card: TradeCard(e), mine: true).frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect) }.foregroundStyle(Theme.ink).listRowBackground(Color(hex: 0x1D1729))
            }
            .overlay { if shown.isEmpty { Text("No card in your collection matches.").foregroundStyle(Theme.soft) } }
            .scrollContentBackground(.hidden).background(.black)
            .searchable(text: $text, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search your collection").autocorrectionDisabled()
            .navigationTitle("Choose your card").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
        .preferredColorScheme(.dark).tint(Theme.lilac)
    }
}
