#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import XCTest
@testable import Jazka

/// Joins two people's books together in memory, the way an online service would.
@MainActor private final class Exchange {
    var people: [String: Trader] = [:], listeners: [String: @MainActor ([Trader]) -> Void] = [:]
    func send() { for (id, f) in listeners { f(people.values.filter { $0.id != id }.sorted { $0.id < $1.id }) } }
}

@MainActor private final class TestBackend: TradeBackend {
    let isPractice = false
    let exchange: Exchange
    var fails = false
    init(_ e: Exchange) { exchange = e }
    func start(mine: Trader, receive: @escaping @MainActor ([Trader]) -> Void) { exchange.people[mine.id] = mine; exchange.listeners[mine.id] = receive; exchange.send() }
    func save(_ mine: Trader) throws { if fails { throw URLError(.notConnectedToInternet) }; exchange.people[mine.id] = mine; exchange.send() }
}

@MainActor final class TradeTests: XCTestCase {
    private func book(_ backend: TradeBackend, folder: URL? = nil) -> TradeBook {
        TradeBook(folder: folder ?? FileManager.default.temporaryDirectory.appending(path: UUID().uuidString), defaults: UserDefaults(suiteName: UUID().uuidString)!, backend: backend)
    }

    private func card(_ query: String, _ price: Double? = nil) -> TradeCard {
        var e = Entry(card: database.search(query).first!, language: .english, database: database)
        if let price { e.printings = [Printing(label: "Normal", amount: price, currency: "USD", source: "Test")] }
        return TradeCard(e)
    }

    func testTwoPeopleMatchOrganiseAndSwap() {
        let x = Exchange(), a = book(TestBackend(x)), b = book(TestBackend(x)), gengar = card("Gengar 5/62", 160), blastoise = card("Blastoise 2/102", 140)
        XCTAssertFalse(a.post(gengar, condition: .nearMint, want: blastoise, name: "0412345678")); XCTAssertNotNil(a.problem)
        XCTAssertTrue(a.post(gengar, condition: .lightlyPlayed, want: blastoise, name: "Jac 0412345678")); XCTAssertEqual(a.me.name, "Jac")
        XCTAssertEqual(b.open.count, 1); XCTAssertEqual(b.fit(b.open[0].post, owned: [blastoise.entryID]), 1)
        XCTAssertTrue(b.post(blastoise, condition: .nearMint, want: gengar, name: "Pal")); XCTAssertEqual(b.fit(b.open[0].post, owned: [blastoise.entryID]), 2)
        XCTAssertTrue(b.offer(blastoise, condition: .nearMint, for: b.open[0], name: ""))
        XCTAssertEqual(a.needsYou, 1)
        let offer = a.offers(on: a.me.posts[0])[0].offer; a.accept(offer.id, on: a.me.posts[0].id)
        let da = a.deals[0], db = b.deals[0]
        XCTAssertEqual(da.id, db.id); XCTAssertEqual(da.get, blastoise); XCTAssertEqual(db.get, gengar); XCTAssertTrue(b.isNew(db)); b.look(at: db); XCTAssertFalse(b.isNew(db))

        XCTAssertFalse(a.suggest(.meet, place: "my place", when: .now + 900, for: da)); XCTAssertFalse(a.suggest(.meet, place: "Library", when: .now - 900, for: da))
        XCTAssertTrue(a.suggest(.meet, place: "Library front desk", when: .now + 86_400, for: da)); XCTAssertEqual(b.arranged(db)?.byMe, false); XCTAssertEqual(b.arranged(db)?.agreed, false); XCTAssertTrue(b.isNew(db))
        b.agree(db); XCTAssertEqual(a.arranged(da)?.agreed, true)
        XCTAssertTrue(b.suggest(.post, place: "", when: .now, for: db)); XCTAssertEqual(a.arranged(da)?.plan.how, .post); XCTAssertEqual(a.arranged(da)?.agreed, false)
        XCTAssertTrue(a.say(" Hello ", in: da)); XCTAssertTrue(b.say("Hi", in: db)); XCTAssertFalse(b.say("  ", in: db)); XCTAssertEqual(a.conversation(da).map(\.message.text), ["Hello", "Hi"]); XCTAssertEqual(a.conversation(da).map(\.mine), [true, false])
        XCTAssertFalse(a.share(PostalAddress(name: "A"), in: da)); XCTAssertTrue(a.share(PostalAddress(name: "A", street: "1 St", suburb: "Town", state: "VIC", postcode: "3000"), in: da)); XCTAssertEqual(b.theirs(db).address?.lines.last, "TOWN VIC 3000")
        XCTAssertFalse(a.setTracking("12", in: da)); XCTAssertTrue(a.setTracking("33a bc 123", in: da)); XCTAssertEqual(b.theirs(db).tracking, "33ABC123")

        XCTAssertTrue(a.received(da)); XCTAssertFalse(b.deals[0].isDone); XCTAssertTrue(b.received(db)); XCTAssertTrue(a.deals[0].isDone); XCTAssertEqual(a.me.swaps, 1)
        b.forget(blastoise.entryID); XCTAssertTrue(a.open.isEmpty, "a card that has gone must not still be offered")
        a.clear(a.deals[0]); XCTAssertTrue(a.me.posts.isEmpty); XCTAssertTrue(a.me.talks.isEmpty)
    }

    func testCallingOffReopensThePost() {
        let x = Exchange(), a = book(TestBackend(x)), b = book(TestBackend(x))
        XCTAssertTrue(a.post(card("Gengar 5/62"), condition: .nearMint, want: nil, name: "Jac")); XCTAssertTrue(b.offer(card("Pikachu 58/102"), condition: .damaged, for: b.open[0], name: "Pal"))
        a.accept(a.offers(on: a.me.posts[0])[0].offer.id, on: a.me.posts[0].id); XCTAssertTrue(a.say("Hi", in: a.deals[0])); a.callOff(a.deals[0])
        XCTAssertTrue(a.deals.isEmpty); XCTAssertTrue(a.me.talks.isEmpty); XCTAssertEqual(b.open.count, 1); XCTAssertTrue(a.offers(on: a.me.posts[0]).isEmpty)
        b.hide(a.me.id); XCTAssertTrue(b.open.isEmpty); b.unhideAll(); XCTAssertEqual(b.open.count, 1)
    }

    func testNothingChangesWhenSavingFails() {
        let backend = TestBackend(Exchange()), a = book(backend); backend.fails = true
        XCTAssertFalse(a.post(card("Gengar 5/62"), condition: .nearMint, want: nil, name: "Jac")); XCTAssertTrue(a.me.posts.isEmpty); XCTAssertNotNil(a.problem)
    }

    func testFinishedSwapUpdatesTheCollection() {
        let c = CardCollection(folder: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString), defaults: UserDefaults(suiteName: UUID().uuidString)!, prices: PriceService(session: URLSession(configuration: .ephemeral)))
        func owned(_ query: String) -> Entry { var e = Entry(card: database.search(query).first!, language: .english, database: database); e.hasPrices = false; return e }
        let gengar = owned("Gengar 5/62"), blastoise = owned("Blastoise 2/102")
        c.add(gengar); c.setQuantity(2, for: gengar.id)
        let got = database.entry(for: TradeCard(blastoise)); XCTAssertEqual(got.id, blastoise.id); XCTAssertEqual(got.cardID, blastoise.cardID); XCTAssertEqual(got.series, blastoise.series)
        XCTAssertFalse(c.swap(give: TradeCard(gengar), get: got)); XCTAssertEqual(c[gengar.id]?.quantity, 1); XCTAssertEqual(c[blastoise.id]?.quantity, 1)
        XCTAssertTrue(c.swap(give: TradeCard(gengar), get: got)); XCTAssertNil(c[gengar.id]); XCTAssertEqual(c[blastoise.id]?.quantity, 2)
        let japanese = Entry(card: database.search("ピカチュウ").first!, language: .japanese, database: database); XCTAssertEqual(database.entry(for: TradeCard(japanese)).id, japanese.id)
        XCTAssertEqual(database.samples(["base1-2", "base1-15", "base1-10", "base1-58"]).count, 4)
    }

    func testRules() {
        XCTAssertEqual(TradeRules.balance(gain: 100, give: 95), .even); XCTAssertEqual(TradeRules.balance(gain: 50, give: 100), .behind(50, unfair: true)); XCTAssertEqual(TradeRules.balance(gain: 100, give: 50), .ahead(50)); XCTAssertEqual(TradeRules.balance(gain: nil, give: 5), .unknown)
        XCTAssertTrue(TradeRules.looksRisky("Send it by PayID first")); XCTAssertFalse(TradeRules.looksRisky("See you at the library"))
        XCTAssertEqual(TradeRules.cleanName("  Ash <b>!! "), "Ash b")
    }

    func testPracticeTraderRespondsAndSurvivesARestart() {
        let samples = [card("Blastoise 2/102", 140), card("Venusaur 15/102", 90), card("Machamp 8/102", 30), card("Mewtwo 10/102", 40)], mine = card("Gengar 5/62", 160), folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let p = PracticeBackend(samples: samples, wanted: mine, delay: .seconds(60)), a = book(p, folder: folder)
        XCTAssertTrue(a.isPractice); XCTAssertEqual(a.open.count, 2); XCTAssertEqual(a.fit(a.open[0].post, owned: [mine.entryID]), 1)
        XCTAssertTrue(a.offer(mine, condition: .nearMint, for: a.open[0], name: "Jac")); XCTAssertTrue(p.answer(a.me)); XCTAssertEqual(p.people[0].posts[0].picked, a.me.offers[0].id)
        XCTAssertTrue(a.post(mine, condition: .nearMint, want: nil, name: "")); XCTAssertTrue(p.answer(a.me)); XCTAssertEqual(p.people[0].offers.count, 1)
        XCTAssertFalse(p.answer(a.me), "answering twice must change nothing")
        a.accept(p.people[0].offers[0].id, on: a.me.posts[0].id)
        let again = PracticeBackend(samples: samples, wanted: mine, delay: .seconds(60)), b = book(again, folder: folder)
        XCTAssertEqual(b.me, a.me); XCTAssertEqual(b.deals.count, 2, "both swaps are still there after a restart"); XCTAssertFalse(b.deals.contains { b.conversation($0).isEmpty })
    }
}
