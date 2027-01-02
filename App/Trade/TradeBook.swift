import Foundation
import Observation

/// Where trades are kept and how they reach other people. `PracticeBackend` is the only one so far: an online one replaces it when Jazka has accounts.
@MainActor protocol TradeBackend: AnyObject {
    /// True while the other people are pretend.
    var isPractice: Bool { get }
    /// Starts sending everyone else's side, now and whenever it changes.
    func start(mine: Trader, receive: @escaping @MainActor ([Trader]) -> Void)
    func save(_ mine: Trader) throws
}

/// A swap you are matched on.
struct Deal: Identifiable, Hashable {
    let id: String               // the accepted offer
    let other: Trader
    let give: TradeCard, get: TradeCard
    let giveCondition: CardCondition, getCondition: CardCondition
    let mine: Bool               // whether it started from your post
    let post: String
    let iHaveIt: Bool, theyHaveIt: Bool
    var isDone: Bool { iHaveIt && theyHaveIt }
}

/// Someone else's post, with who it belongs to.
struct OpenTrade: Identifiable, Hashable {
    let trader: Trader
    let post: TradePost
    var id: String { trader.id + "/" + post.id }
}

@MainActor @Observable
final class TradeBook {
    private(set) var me: Trader
    private(set) var others: [Trader] = []
    private(set) var hidden: Set<String>
    private(set) var seen: [String: Date]
    var problem: String?
    /// A card in the collection whose "Trade this card" button was tapped.
    var starting: String?

    @ObservationIgnored private let backend: TradeBackend
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let file: URL

    var isPractice: Bool { backend.isPractice }

    init(folder: URL? = nil, defaults: UserDefaults = .standard, backend: TradeBackend) {
        let place = folder ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appending(path: backend.isPractice ? "PracticeTrades" : "Trades", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: place, withIntermediateDirectories: true)
        file = place.appending(path: "mine.json"); self.defaults = defaults; self.backend = backend
        me = (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(Trader.self, from: $0) } ?? Trader(id: TradeRules.newID())
        hidden = Set(defaults.stringArray(forKey: "hiddenTraders") ?? [])
        seen = (defaults.dictionary(forKey: "seenSwaps") as? [String: Double] ?? [:]).mapValues { Date(timeIntervalSince1970: $0) }
        backend.start(mine: me) { [weak self] people in self?.others = people }
    }

    #if DEBUG
    func reload(_ people: [Trader]) { others = people }
    #endif

    /// Changes your own side. If it cannot be saved, nothing changes.
    @discardableResult
    private func change(_ edit: (inout Trader) -> Void) -> Bool {
        let before = me
        edit(&me); problem = nil
        do {
            try JSONEncoder().encode(me).write(to: file, options: .atomic)
            try backend.save(me)
            return true
        } catch { me = before; problem = "That did not save. Try again."; return false }
    }

    // MARK: Looking

    /// Posts by other people that nobody has matched yet.
    var open: [OpenTrade] {
        others.filter { !hidden.contains($0.id) }.flatMap { t in t.posts.filter { $0.picked == nil }.map { OpenTrade(trader: t, post: $0) } }.sorted { $0.post.posted > $1.post.posted }
    }

    func trader(_ id: String) -> Trader? { others.first { $0.id == id } }
    func myOffer(on trade: OpenTrade) -> TradeOffer? { me.offers.first { $0.to == trade.trader.id && $0.post == trade.post.id } }

    /// Offers on one of your posts that still need an answer.
    func offers(on post: TradePost) -> [(trader: Trader, offer: TradeOffer)] {
        others.flatMap { t in t.offers.filter { $0.to == me.id && $0.post == post.id && !post.declined.contains($0.id) }.map { (t, $0) } }.sorted { $0.offer.made < $1.offer.made }
    }

    /// 2 when you each have what the other wants, 1 when one side fits, 0 when neither does.
    func fit(_ post: TradePost, owned: Set<String>) -> Int {
        let wishes = Set(me.posts.filter { $0.received == nil }.compactMap { $0.want?.entryID })
        let theyHave = wishes.contains(post.have.entryID), iHave = post.want.map { owned.contains($0.entryID) } ?? true
        return theyHave && iHave ? 2 : theyHave || iHave ? 1 : 0
    }

    var deals: [Deal] {
        let fromPosts: [Deal] = me.posts.compactMap { p in
            guard let picked = p.picked, let t = others.first(where: { $0.offers.contains { $0.id == picked } }), let o = t.offers.first(where: { $0.id == picked }) else { return nil }
            return Deal(id: o.id, other: t, give: p.have, get: o.card, giveCondition: p.condition, getCondition: o.condition, mine: true, post: p.id, iHaveIt: p.received != nil, theyHaveIt: o.received != nil)
        }
        let fromOffers: [Deal] = me.offers.compactMap { o in
            guard let t = trader(o.to), let p = t.posts.first(where: { $0.id == o.post }), p.picked == o.id else { return nil }
            return Deal(id: o.id, other: t, give: o.card, get: p.have, giveCondition: o.condition, getCondition: p.condition, mine: false, post: p.id, iHaveIt: o.received != nil, theyHaveIt: p.received != nil)
        }
        return fromPosts + fromOffers
    }

    // MARK: Posting and offering

    /// Returns what is wrong, or nil when the name is set.
    private func takeName(_ raw: String) -> String? {
        if !me.name.isEmpty { return nil }
        let name = TradeRules.cleanName(raw)
        guard name.filter(\.isLetter).count >= 2 else { return "Pick a trading name first, at least two letters. Leave out phone numbers." }
        me.name = name
        return nil
    }

    func post(_ card: TradeCard, condition: CardCondition, want: TradeCard?, name: String) -> Bool {
        if me.posts.count >= TradeRules.mostPosts { problem = "You can have \(TradeRules.mostPosts) trades up at once. Take one down first."; return false }
        if let wrong = takeName(name) { problem = wrong; return false }
        return change { $0.posts.insert(TradePost(have: card, condition: condition, want: want), at: 0) }
    }

    func offer(_ card: TradeCard, condition: CardCondition, for trade: OpenTrade, name: String) -> Bool {
        if me.offers.count >= TradeRules.mostOffers { problem = "You have a lot of offers out. Take one back first."; return false }
        if let wrong = takeName(name) { problem = wrong; return false }
        return change { $0.offers.insert(TradeOffer(to: trade.trader.id, post: trade.post.id, card: card, condition: condition), at: 0) }
    }

    func takeDown(_ post: String) { change { t in if let p = t.posts.first(where: { $0.id == post })?.picked { t.talks[p] = nil }; t.posts.removeAll { $0.id == post } } }
    func takeBack(_ offer: String) { change { t in t.offers.removeAll { $0.id == offer }; t.talks[offer] = nil } }
    func accept(_ offer: String, on post: String) { change { t in t.editPost(post) { $0.picked = offer } } }
    func decline(_ offer: String, on post: String) { change { t in t.editPost(post) { $0.declined.append(offer) } } }

    func callOff(_ deal: Deal) {
        if deal.mine { change { t in t.editPost(deal.post) { $0.declined.append(deal.id); $0.picked = nil }; t.talks[deal.id] = nil } } else { takeBack(deal.id) }
    }

    /// You have your new card. Returns true when it was saved.
    func received(_ deal: Deal) -> Bool {
        change { t in
            t.swaps += 1
            if deal.mine { t.editPost(deal.post) { $0.received = .now } } else if let i = t.offers.firstIndex(where: { $0.id == deal.id }) { t.offers[i].received = .now }
        }
    }

    func clear(_ deal: Deal) { if deal.mine { takeDown(deal.post) } else { takeBack(deal.id) } }

    /// Once your last copy of a card has gone, nothing else of yours may still offer it.
    func forget(_ entryID: String) {
        let busy = Set(deals.map(\.id))
        change { t in t.posts.removeAll { $0.picked == nil && $0.received == nil && $0.have.entryID == entryID }; t.offers.removeAll { $0.received == nil && !busy.contains($0.id) && $0.card.entryID == entryID } }
    }

    func hide(_ trader: String) { hidden.insert(trader); defaults.set(Array(hidden), forKey: "hiddenTraders") }
    func unhideAll() { hidden = []; defaults.removeObject(forKey: "hiddenTraders") }

    // MARK: Organising

    func mine(_ deal: Deal) -> SwapTalk { me.talks[deal.id] ?? SwapTalk() }
    func theirs(_ deal: Deal) -> SwapTalk { trader(deal.other.id)?.talks[deal.id] ?? SwapTalk() }

    struct Arranged: Equatable { var plan: SwapPlan, byMe: Bool, agreed: Bool }

    /// The newest suggestion from either side, and whether the other person has said yes.
    func arranged(_ deal: Deal) -> Arranged? {
        let a = mine(deal), b = theirs(deal)
        guard let plan = [a.plan, b.plan].compactMap({ $0 }).max(by: { $0.made < $1.made }) else { return nil }
        let byMe = plan == a.plan
        return Arranged(plan: plan, byMe: byMe, agreed: (byMe ? b : a).agreed == plan.made)
    }

    func conversation(_ deal: Deal) -> [(message: TradeMessage, mine: Bool)] {
        (mine(deal).messages.map { ($0, true) } + theirs(deal).messages.map { ($0, false) }).sorted { $0.0.sent < $1.0.sent }.suffix(80).map { (message: $0.0, mine: $0.1) }
    }

    /// The last thing they did.
    private func news(_ deal: Deal) -> Date {
        let t = theirs(deal)
        return ([t.plan?.made, t.agreed].compactMap { $0 } + t.messages.map(\.sent)).max() ?? .distantPast
    }

    /// Later than anything they sent, even when their clock runs ahead.
    private func stamp(_ deal: Deal) -> Date { max(.now, news(deal).addingTimeInterval(0.001)) }

    func suggest(_ how: SwapPlan.How, place: String, when: Date, for deal: Deal) -> Bool {
        if how == .meet, let wrong = TradeRules.problem(place: place, when: when) { problem = wrong; return false }
        let plan = SwapPlan(how: how, place: how == .meet ? String(place.trimmingCharacters(in: .whitespaces).prefix(80)) : "", when: how == .meet ? when : nil, made: stamp(deal))
        return change { $0.talks[deal.id, default: SwapTalk()].plan = plan }
    }

    func agree(_ deal: Deal) { if let a = arranged(deal), !a.byMe { change { $0.talks[deal.id, default: SwapTalk()].agreed = a.plan.made } } }

    func say(_ raw: String, in deal: Deal) -> Bool {
        let text = String(raw.trimmingCharacters(in: .whitespacesAndNewlines).prefix(300)); guard !text.isEmpty else { return false }
        let now = stamp(deal)
        return change { $0.talks[deal.id, default: SwapTalk()].messages.append(TradeMessage(text: text, sent: now)) }
    }

    func share(_ address: PostalAddress, in deal: Deal) -> Bool {
        guard address.isComplete else { problem = "Add your name, street, suburb and postcode."; return false }
        return change { $0.talks[deal.id, default: SwapTalk()].address = address }
    }

    func setTracking(_ raw: String, in deal: Deal) -> Bool {
        guard let n = TradeRules.tracking(raw) else { problem = "That tracking number looks too short."; return false }
        return change { $0.talks[deal.id, default: SwapTalk()].tracking = n }
    }

    // MARK: What needs you

    func isNew(_ deal: Deal) -> Bool { !deal.iHaveIt && (seen[deal.id].map { news(deal) > $0 } ?? true) }

    func look(at deal: Deal) {
        let n = max(news(deal), Date(timeIntervalSince1970: 1)); guard seen[deal.id] != n else { return }
        seen[deal.id] = n; defaults.set(seen.mapValues(\.timeIntervalSince1970), forKey: "seenSwaps")
    }

    var needsYou: Int { me.posts.filter { $0.picked == nil }.reduce(0) { $0 + offers(on: $1).count } + deals.filter(isNew).count }
}

private extension Trader {
    mutating func editPost(_ id: String, _ edit: (inout TradePost) -> Void) {
        if let i = posts.firstIndex(where: { $0.id == id }) { edit(&posts[i]) }
    }
}
