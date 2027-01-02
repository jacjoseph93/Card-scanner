import SwiftUI

/// Trading: post a card, match with someone, then organise swapping it in person or by post.
struct TradeView: View {
    let database: CardDatabase
    @Binding var path: [TradeRoute]
    let startScanning: () -> Void
    @Environment(CardCollection.self) private var collection
    @Environment(TradeBook.self) private var book

    /// Everyone else's posts you have not answered yet, best matches first.
    private var found: [(trade: OpenTrade, fit: Int)] {
        let owned = Set(collection.entries.map(\.id)), all = book.open.filter { book.myOffer(on: $0) == nil }.map { (trade: $0, fit: book.fit($0.post, owned: owned)) }
        return [2, 1, 0].flatMap { n in all.filter { $0.fit == n } }
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    ChromeTitle(text: "TRADE").frame(minHeight: 44)
                    if book.isPractice { practice }
                    if collection.entries.isEmpty {
                        Button(action: startScanning) { Text("Scan a card first").frame(maxWidth: .infinity) }.buttonStyle(ShineButton())
                    } else {
                        Button { path.append(.new(nil)) } label: { Text("Post a trade").frame(maxWidth: .infinity) }.buttonStyle(ShineButton())
                    }
                    trades
                }
                .padding(.horizontal, 16).padding(.bottom, 20)
            }
            .background(.black).toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: TradeRoute.self) { route in
                switch route {
                case .new(let id): NewTradeView(database: database, path: $path, have: id)
                case .trade(let id): OpenTradeView(id: id, path: $path)
                case .post(let id): MyPostView(id: id, path: $path)
                case .deal(let id): DealView(id: id, database: database, path: $path)
                }
            }
        }
    }

    private var practice: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label("Practice mode", systemImage: "person.2.fill").font(.subheadline.weight(.bold))
            Text("These traders are pretend and live only on this phone. Try everything: your collection won’t change.").font(.footnote).foregroundStyle(Theme.soft)
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glossy(Color(hex: 0x2A1D45)).accessibilityElement(children: .combine)
    }

    // MARK: The lists, each with a plain heading and only when there is something in it

    @ViewBuilder private var trades: some View {
        let found = found, matches = found.filter { $0.fit > 0 }, rest = found.filter { $0.fit == 0 }
        let deals = book.deals, matched = Set(deals.map(\.post)), posts = book.me.posts.filter { !matched.contains($0.id) }, waiting = book.me.offers.filter { o in !deals.contains { $0.id == o.id } }
        if found.isEmpty && deals.isEmpty && posts.isEmpty && waiting.isEmpty { empty }
        if !deals.isEmpty || !posts.isEmpty || !waiting.isEmpty {
            heading("Your trades")
            LazyVStack(spacing: 12) {
                ForEach(deals) { d in row(.deal(d.id)) { TradeRow(give: d.give, get: d.get, mine: true, title: "With \(d.other.name)", note: state(d), tag: book.isNew(d) ? "New" : "", bright: true) } }
                ForEach(posts) { p in
                    let offers = book.offers(on: p).count
                    row(.post(p.id)) { TradeRow(give: p.have, get: p.want, mine: true, title: "You posted this", note: offers == 0 ? "No offers yet" : "\(offers) offer\(offers == 1 ? "" : "s") to answer", tag: offers > 0 ? "New" : "", bright: true) }
                }
                ForEach(waiting) { o in
                    if let t = book.trader(o.to), let p = t.posts.first(where: { $0.id == o.post }) {
                        row(.trade(t.id + "/" + p.id)) { TradeRow(give: o.card, get: p.have, mine: true, title: "You offered this to \(t.name)", note: p.declined.contains(o.id) ? "They passed on your offer" : "Waiting for an answer", tag: "", bright: false) }
                    }
                }
            }
        }
        if !matches.isEmpty { heading("Matches for you"); LazyVStack(spacing: 12) { ForEach(matches, id: \.trade.id) { m in theirs(m.trade, tag: tag(m.trade.post, fit: m.fit), bright: m.fit == 2) } } }
        if !rest.isEmpty { heading("Up for trade"); LazyVStack(spacing: 12) { ForEach(rest, id: \.trade.id) { r in theirs(r.trade, tag: "", bright: false) } } }
        if !book.hidden.isEmpty { Button("Show hidden people again") { book.unhideAll() }.font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 44) }
    }

    private func heading(_ text: String) -> some View { Text(text).font(.title3.bold()).padding(.top, 8).accessibilityAddTraits(.isHeader) }

    private func row<Content: View>(_ route: TradeRoute, @ViewBuilder label: () -> Content) -> some View {
        Button { path.append(route) } label: { label() }.buttonStyle(.plain)
    }

    private func theirs(_ t: OpenTrade, tag: String, bright: Bool) -> some View {
        row(.trade(t.id)) { TradeRow(give: t.post.have, get: t.post.want, mine: false, title: t.trader.name, note: t.post.condition.label, tag: tag, bright: bright) }
    }

    private func tag(_ post: TradePost, fit: Int) -> String {
        if post.want == nil { return fit == 2 ? "Has a card you want" : "Open to offers" }
        return fit == 2 ? "It’s a match" : post.want.map { collection[$0.entryID] != nil } == true ? "They want yours" : "They have yours"
    }

    private func state(_ d: Deal) -> String {
        if d.isDone { return "Swap complete" }
        if d.iHaveIt { return "Waiting for \(d.other.name)" }
        guard let a = book.arranged(d) else { return "Matched! Organise it" }
        if !a.agreed { return a.byMe ? "Waiting for a yes" : "They suggested a plan" }
        return a.plan.how == .post ? "Both posting" : a.plan.when.map { "Meeting \($0.formatted(.dateTime.weekday().hour().minute()))" } ?? "Meeting"
    }

    private var empty: some View {
        VStack(spacing: 10) {
            Text("No trades up yet").font(.title2.bold())
            Text("Post a card you’d swap and pick the one you want for it.").foregroundStyle(Theme.soft).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 44)
    }
}

enum TradeRoute: Hashable { case new(String?), trade(String), post(String), deal(String) }

// MARK: Posting a card

struct NewTradeView: View {
    let database: CardDatabase
    @Binding var path: [TradeRoute]
    @State var have: String?
    @Environment(CardCollection.self) private var collection
    @Environment(TradeBook.self) private var book
    @State private var want: TradeCard?
    @State private var condition = CardCondition.nearMint
    @State private var name = ""
    @State private var choosing = false
    @State private var searching = false

    var body: some View {
        TradePage(title: "Post a trade") {
            VStack(alignment: .leading, spacing: 12) {
                Text("Your card").font(.title3.bold())
                if let id = have, let e = collection[id] { CardLine(card: TradeCard(e), mine: true) }
                Button(have == nil ? "Choose from your collection" : "Choose a different card") { choosing = true }.buttonStyle(RaisedButton())
                if have != nil { ConditionPicker(condition: $condition) }
            }
            .tradePanel()
            VStack(alignment: .leading, spacing: 12) {
                Text("What you’d like for it").font(.title3.bold())
                if let want { CardLine(card: want, mine: false) } else { Text("Any offer").foregroundStyle(Theme.soft) }
                HStack(spacing: 10) {
                    Button(want == nil ? "Pick a card" : "Pick another") { searching = true }.buttonStyle(RaisedButton())
                    if want != nil { Button("Any offer") { want = nil }.buttonStyle(RaisedButton()) }
                }
            }
            .tradePanel()
            NameField(name: $name)
            Problem()
            Button { send() } label: { Text("Post trade").frame(maxWidth: .infinity) }.buttonStyle(ShineButton()).disabled(have == nil).opacity(have == nil ? 0.5 : 1)
        }
        .sheet(isPresented: $choosing) { OwnCardPicker { have = $0.id } }
        .sheet(isPresented: $searching) { SearchView(database: database, title: "Card you want") { card, language in want = TradeCard(Entry(card: card, language: language, database: database)) } }
        .onAppear { book.problem = nil }
    }

    private func send() {
        guard let id = have, let e = collection[id], book.post(TradeCard(e), condition: condition, want: want, name: name) else { return }
        path.removeAll()
    }
}

// MARK: Someone else's trade

struct OpenTradeView: View {
    let id: String
    @Binding var path: [TradeRoute]
    @Environment(CardCollection.self) private var collection
    @Environment(TradeBook.self) private var book
    @State private var mine: String?
    @State private var condition = CardCondition.nearMint
    @State private var name = ""
    @State private var choosing = false

    private var trade: OpenTrade? {
        for t in book.others { for p in t.posts where t.id + "/" + p.id == id { return OpenTrade(trader: t, post: p) } }
        return nil
    }

    var body: some View {
        if let trade { page(trade) } else { TradePage(title: "Trade") { Text("This trade has been taken down.").foregroundStyle(Theme.soft) } }
    }

    private func page(_ t: OpenTrade) -> some View {
        let offer = book.myOffer(on: t), chosen = mine.flatMap { collection[$0] }.map { TradeCard($0) }
        return TradePage(title: t.trader.name) {
            SwapPair(give: offer?.card ?? chosen ?? t.post.want, get: t.post.have, giveTitle: offer == nil && chosen == nil ? "They want" : "You give", giveMine: offer != nil || chosen != nil)
            Text("\(t.post.condition.label), \(t.trader.swaps) swap\(t.trader.swaps == 1 ? "" : "s") done").font(.subheadline).foregroundStyle(Theme.soft).frame(maxWidth: .infinity)
            if let offer {
                if let deal = book.deals.first(where: { $0.id == offer.id }) {
                    Button { path = [.deal(deal.id)] } label: { Text("You matched! Organise the swap").frame(maxWidth: .infinity) }.buttonStyle(ShineButton())
                } else {
                    let passed = t.post.declined.contains(offer.id)
                    VStack(alignment: .leading, spacing: 10) {
                        Text(passed ? "\(t.trader.name) passed on this one" : "Your offer is in").font(.title3.bold())
                        Text(passed ? "Take it back and you can offer a different card." : "You’ll see it under Your trades when \(t.trader.name) answers.").foregroundStyle(Theme.soft)
                        Button("Take my offer back") { book.takeBack(offer.id) }.buttonStyle(RaisedButton())
                    }
                    .tradePanel()
                }
            } else if t.post.picked != nil {
                Text("This card has been swapped.").foregroundStyle(Theme.soft).frame(maxWidth: .infinity)
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Your offer").font(.title3.bold())
                    if let chosen {
                        CardLine(card: chosen, mine: true)
                        BalanceLine(gain: t.post.have, give: chosen)
                        ConditionPicker(condition: $condition)
                    } else if let want = t.post.want { Text("\(want.title) isn’t in your collection, but you can offer another card.").foregroundStyle(Theme.soft) }
                    Button(chosen == nil ? "Choose a card to offer" : "Offer a different card") { choosing = true }.buttonStyle(RaisedButton())
                }
                .tradePanel()
                if let chosen {
                    NameField(name: $name)
                    Problem()
                    Button { if book.offer(chosen, condition: condition, for: t, name: name) { path.removeAll() } } label: { Text("Send offer").frame(maxWidth: .infinity) }.buttonStyle(ShineButton())
                }
            }
            SafetyNote()
            Button("Hide \(t.trader.name)") { path.removeAll(); book.hide(t.trader.id) }.font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 44)
        }
        .sheet(isPresented: $choosing) { OwnCardPicker { mine = $0.id } }
        .onAppear { book.problem = nil; if mine == nil, let want = t.post.want, collection[want.entryID] != nil { mine = want.entryID } }
    }
}

// MARK: Your trade, before it is matched

struct MyPostView: View {
    let id: String
    @Binding var path: [TradeRoute]
    @Environment(CardCollection.self) private var collection
    @Environment(TradeBook.self) private var book
    @State private var unsure: String?

    var body: some View {
        TradePage(title: "Your trade") {
            if let post = book.me.posts.first(where: { $0.id == id }) {
                let offers = book.offers(on: post)
                SwapPair(give: post.have, get: post.want, giveTitle: "You have", getTitle: "You want", giveMine: true)
                Text("Offers").font(.title3.bold())
                if offers.isEmpty { Text("No offers yet. They show up here, and a number appears on the Trade tab.").foregroundStyle(Theme.soft) }
                ForEach(offers, id: \.offer.id) { item in
                    VStack(alignment: .leading, spacing: 12) {
                        CardLine(card: item.offer.card, mine: false)
                        Text("\(item.offer.condition.label), from \(item.trader.name)").font(.subheadline).foregroundStyle(Theme.soft)
                        BalanceLine(gain: item.offer.card, give: post.have)
                        if unsure == item.offer.id { Text("Your card is worth a lot more than this one. Swap anyway?").font(.subheadline.weight(.semibold)) }
                        HStack(spacing: 10) {
                            Button(unsure == item.offer.id ? "Swap anyway" : "Accept") { accept(item.offer, post) }.buttonStyle(ShineButton())
                            Button("No thanks") { book.decline(item.offer.id, on: id) }.buttonStyle(RaisedButton())
                        }
                    }
                    .tradePanel()
                }
                Problem()
                Button("Take this trade down", role: .destructive) { path.removeAll(); book.takeDown(id) }.frame(maxWidth: .infinity, minHeight: 44)
            } else { Text("This trade has been taken down.").foregroundStyle(Theme.soft) }
        }
        .onAppear { book.problem = nil }
    }

    private func accept(_ offer: TradeOffer, _ post: TradePost) {
        if unsure != offer.id, case .behind(_, unfair: true) = TradeRules.balance(gain: collection.value(offer.card), give: collection.value(post.have)) { unsure = offer.id; return }
        book.accept(offer.id, on: id)
        if book.problem == nil { path = [.deal(offer.id)] }
    }
}
