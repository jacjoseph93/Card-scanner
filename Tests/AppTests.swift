#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import UIKit
import XCTest
@testable import Jazka

@MainActor final class CollectionTests: XCTestCase {
    private func make(_ folder: URL? = nil) -> (CardCollection, URL) {
        let f = folder ?? FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let offline = URLSessionConfiguration.ephemeral; offline.protocolClasses = [NoNetwork.self]
        let c = CardCollection(folder: f, defaults: UserDefaults(suiteName: UUID().uuidString)!, prices: PriceService(session: URLSession(configuration: offline)))
        c.currency = "USD"; c.keepPrice = 5
        return (c, f)
    }

    private func entry(_ query: String, _ price: Double? = nil) -> Entry {
        var e = Entry(card: database.search(query).first!, language: .english, database: database)
        if let price { e.printings = [Printing(label: "Normal", amount: price, currency: "USD", source: "Test")]; e.priced = .now }
        return e
    }

    func testAddSaveReload() {
        let (c, folder) = make(); let e = entry("Pikachu 58/102", 7)
        XCTAssertTrue(c.add(e, photo: UIGraphicsImageRenderer(size: CGSize(width: 10, height: 14)).image { $0.fill(CGRect(x: 0, y: 0, width: 10, height: 14)) }))
        XCTAssertFalse(c.add(e)); c.setQuantity(3, for: e.id); c.saveNow()
        let (again, _) = make(folder)
        XCTAssertEqual(again.count, 3); XCTAssertEqual(again.total, 21, accuracy: 0.001); XCTAssertNotNil(again.photo(e.id))
        again.setQuantity(0, for: e.id); XCTAssertTrue(again.entries.isEmpty); XCTAssertNil(again.photo(e.id))
    }

    func testKeepers() {
        let (c, _) = make(); var e = entry("Pikachu 58/102", 7)
        XCTAssertTrue(c.isKeeper(e)); XCTAssertTrue(e.looksBasic)
        e.printings = [Printing(label: "Normal", amount: 0.1, currency: "USD", source: "Test"), Printing(label: "Reverse holo", amount: 9, currency: "USD", source: "Test")]
        XCTAssertFalse(c.isKeeper(e)); XCTAssertEqual(c.hiddenKeeper(e)?.label, "Reverse holo")
    }

    func testCSV() {
        let (c, _) = make(); c.add(entry("Pikachu 58/102", 7)); let text = c.csv()
        XCTAssertTrue(text.contains("\"Pikachu\"")); XCTAssertTrue(text.contains("\"7.00\"")); XCTAssertEqual(text.components(separatedBy: "\r\n").count, 2)
    }

    func testScanNeedsTwoAgreeingFramesAndAddsOnce() {
        let (c, _) = make(); let model = ScanModel(database: database, collection: c); let card = database.search("Pikachu 58/102").first!
        let read = CardRead(lines: lines([(0.05, "Pikachu"), (0.95, "58/102")]), database: database)
        let good = FrameReading(read: read, match: CardMatch(best: card, sure: true, others: [], language: .english), photo: nil)
        model.receive(good); XCTAssertEqual(c.count, 0)
        model.receive(good); XCTAssertEqual(c.count, 1); XCTAssertTrue(model.isNew)
        for _ in 0..<5 { model.receive(good) }
        XCTAssertEqual(c.count, 1)
        model.receive(nil, now: Date.now + 2); model.receive(good, now: Date.now + 3); model.receive(good, now: Date.now + 3.2)
        XCTAssertEqual(c.count, 1); XCTAssertFalse(model.isNew)
    }

    func testCountingDoubles() {
        let (c, _) = make(); let e = entry("Pikachu 58/102", 7)
        c.add(e); c.add(e); XCTAssertEqual(c.count, 1)
        c.countRepeats = true; c.add(e); XCTAssertEqual(c.count, 2)
    }

    func testNamesInYourOrder() {
        let (c, _) = make(); let card = database.search("ピカチュウ 025/165").first!, e = Entry(card: card, language: .japanese, database: database)
        XCTAssertEqual(c.title(e), "Pikachu"); XCTAssertEqual(c.secondName(e), "ピカチュウ")
        c.englishFirst = false; XCTAssertEqual(c.title(e), "ピカチュウ"); XCTAssertEqual(c.secondName(e), "Pikachu")
        XCTAssertEqual(e.series, "Scarlet & Violet"); XCTAssertEqual(e.type, "L")
    }

    func testUnsureCardAsks() {
        let (c, _) = make(); let model = ScanModel(database: database, collection: c); let options = Array(database.search("Pikachu").prefix(3))
        let read = CardRead(lines: lines([(0.05, "Pikachu"), (0.95, "58/102")]), database: database)
        for _ in 0..<10 { model.receive(FrameReading(read: read, match: CardMatch(best: options[0], sure: false, others: Array(options.dropFirst()), language: .english), photo: nil)) }
        XCTAssertEqual(model.question?.options.count, 3)
        model.answer(options[1]); XCTAssertNil(model.question); XCTAssertEqual(c.count, 1)
    }
}

final class NoNetwork: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() { client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet)) }
    override func stopLoading() {}
}
