import UIKit
import XCTest
@testable import CardScanner

@MainActor final class CollectionTests: XCTestCase {
    private func make(_ folder: URL? = nil) -> (CardCollection, URL) {
        let f = folder ?? URL.temporaryDirectory.appending(path: UUID().uuidString)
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

/// Draws a plain card with real text and reads it back through the phone's own text reader.
final class ReadingTests: XCTestCase {
    private func picture(_ rows: [(y: CGFloat, size: CGFloat, text: String)]) -> CGImage {
        let size = CGSize(width: 1000, height: 1397), format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            UIColor(red: 0.98, green: 0.95, blue: 0.82, alpha: 1).setFill(); ctx.fill(CGRect(origin: .zero, size: size))
            UIColor(red: 0.3, green: 0.6, blue: 0.7, alpha: 1).setFill(); ctx.fill(CGRect(x: 80, y: 170, width: 840, height: 480))
            for r in rows { (r.text as NSString).draw(at: CGPoint(x: 80, y: r.y), withAttributes: [.font: UIFont.systemFont(ofSize: r.size, weight: .semibold), .foregroundColor: UIColor.black]) }
        }.cgImage!
    }

    private func check(_ rows: [(CGFloat, CGFloat, String)], set: String, number: String, language: Language) throws {
        let image = picture(rows.map { (y: $0.0, size: $0.1, text: $0.2) })
        guard let r = TextRecognizer.identify(image, matcher: CardMatcher(database: database)) else { throw XCTSkip("Text reading is not available in this simulator") }
        print("READ \(language.rawValue):", r.read.nameLines.prefix(3), r.read.printedNumber, r.match.best.map { "\(database.set(of: $0).id)-\($0.local)" } ?? "none", r.match.sure)
        XCTAssertEqual(r.match.best.map { database.set(of: $0).id }, set); XCTAssertEqual(r.match.best?.local, number); XCTAssertEqual(r.match.language, language)
    }

    func testReadsEnglish() throws {
        try check([(70, 64, "Pikachu"), (690, 30, "NO. 0025  Mouse Pokémon"), (800, 44, "Gnaw   20"), (1290, 32, "MEW EN  025/165")], set: "sv03.5", number: "025", language: .english)
    }
    func testReadsJapanese() throws {
        try check([(70, 64, "ピカチュウ"), (690, 30, "No.0025  ねずみポケモン"), (800, 44, "じゅうでん"), (900, 32, "このポケモンにつける。そして山札を切る。"), (1290, 32, "sv2a  025/165")], set: "SV2a", number: "025", language: .japanese)
    }
    func testReadsChinese() throws {
        try check([(70, 64, "皮卡丘"), (690, 30, "No.0025  鼠寶可夢"), (800, 44, "充電"), (900, 32, "從自己的牌庫選擇1張能量卡"), (1290, 32, "sv2aF  025/165")], set: "SV2a", number: "025", language: .traditionalChinese)
    }
}
