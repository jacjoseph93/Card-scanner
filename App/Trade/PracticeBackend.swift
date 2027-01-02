import Foundation

/// Pretend traders who live only on this phone, so trading can be tried before Jazka has online accounts.
/// Nothing here leaves the phone, and a practice swap never changes the real collection.
@MainActor final class PracticeBackend: TradeBackend {
    let isPractice = true
    private(set) var people: [Trader]
    private let samples: [TradeCard]
    private let delay: Duration
    private var receive: (@MainActor ([Trader]) -> Void)?
    private var thinking: Task<Void, Never>?

    /// `wanted` is a card you own, so that one of the pretend posts is always a match you can make.
    init(samples: [TradeCard], wanted: TradeCard?, delay: Duration = .seconds(2)) {
        self.samples = samples; self.delay = delay
        var robin = Trader(id: "practice-robin", name: "Robin (practice)", swaps: 4), sam = Trader(id: "practice-sam", name: "Sam (practice)", swaps: 1)
        if let first = samples.first { robin.posts = [TradePost(id: "practice-1", posted: .now.addingTimeInterval(-3600), have: first, condition: .nearMint, want: wanted ?? samples.dropFirst().first)] }
        if let other = samples.dropFirst(2).first { sam.posts = [TradePost(id: "practice-2", posted: .now.addingTimeInterval(-7200), have: other, condition: .lightlyPlayed, want: nil)] }
        people = [robin, sam]
    }

    func start(mine: Trader, receive: @escaping @MainActor ([Trader]) -> Void) {
        self.receive = receive; receive(people)
        // Practice answers are not kept, so anything still waiting is answered again after a restart.
        replay(mine); save(mine)
    }

    func save(_ mine: Trader) {
        thinking?.cancel()
        thinking = Task { [weak self, delay] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled, let self, self.answer(mine) else { return }
            self.receive?(self.people)
        }
    }

    /// Puts back the pretend side of swaps that were under way when the app closed.
    private func replay(_ mine: Trader) {
        for post in mine.posts { if let picked = post.picked { people[0].offers.append(TradeOffer(id: picked, to: mine.id, post: post.id, card: post.want ?? samples.last ?? post.have, condition: .nearMint)) } }
        for offer in mine.offers { for t in people.indices where people[t].id == offer.to { for p in people[t].posts.indices where people[t].posts[p].id == offer.post && mine.talks[offer.id] != nil { people[t].posts[p].picked = offer.id } } }
        if answer(mine) { receive?(people) }
    }

    /// Lets the pretend people respond to your side. Returns true when something changed.
    @discardableResult
    func answer(_ mine: Trader) -> Bool {
        let before = people
        for t in people.indices {
            // They take any offer on their post, and drop a match you called off.
            for p in people[t].posts.indices {
                let offers = mine.offers.filter { $0.to == people[t].id && $0.post == people[t].posts[p].id }
                if let picked = people[t].posts[p].picked, !offers.contains(where: { $0.id == picked }) { people[t].posts[p].picked = nil; people[t].posts[p].received = nil; people[t].talks[picked] = nil }
                if people[t].posts[p].picked == nil { people[t].posts[p].picked = offers.first?.id }
            }
            people[t].offers.removeAll { o in !mine.posts.contains { $0.id == o.post && !$0.declined.contains(o.id) } }
        }
        // Robin makes an offer on anything you post.
        for post in mine.posts where post.picked == nil && post.declined.isEmpty && !people[0].offers.contains(where: { $0.post == post.id }) {
            if let card = post.want ?? samples.last { people[0].offers.append(TradeOffer(to: mine.id, post: post.id, card: card, condition: .nearMint)) }
        }
        for t in people.indices {
            let matched: [(id: String, done: Bool)] = people[t].posts.compactMap { p in p.picked.map { id in (id, mine.offers.first { $0.id == id }?.received != nil) } }
                + people[t].offers.compactMap { o in mine.posts.first { $0.picked == o.id }.map { (o.id, $0.received != nil) } }
            for deal in matched {
                var talk = people[t].talks[deal.id] ?? SwapTalk(); let yours = mine.talks[deal.id] ?? SwapTalk()
                let latest = [yours.plan?.made, yours.messages.last?.sent].compactMap { $0 }.max() ?? .distantPast, now = max(.now, latest.addingTimeInterval(0.001))
                if talk.messages.isEmpty { talk.messages.append(TradeMessage(text: "Hi! Happy to swap. Where and when suits you?", sent: now)) }
                if let plan = yours.plan, talk.agreed != plan.made {
                    talk.agreed = plan.made
                    talk.messages.append(TradeMessage(text: plan.how == .meet ? "That works for me. See you there!" : "Posting works. I’ve shared my address.", sent: now))
                    if plan.how == .post { talk.address = PostalAddress(name: "Robin Practice", street: "1 Example Street", suburb: "Sampletown", state: "VIC", postcode: "0000") }
                } else if let last = yours.messages.last, last.sent > (talk.messages.last?.sent ?? .distantPast) { talk.messages.append(TradeMessage(text: "No worries!", sent: now)) }
                if !yours.tracking.isEmpty, talk.tracking.isEmpty { talk.tracking = "PRACTICE123" }
                people[t].talks[deal.id] = talk
                if deal.done {
                    for p in people[t].posts.indices where people[t].posts[p].picked == deal.id && people[t].posts[p].received == nil { people[t].posts[p].received = now }
                    for o in people[t].offers.indices where people[t].offers[o].id == deal.id && people[t].offers[o].received == nil { people[t].offers[o].received = now }
                }
            }
        }
        return people != before
    }
}
