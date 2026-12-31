import Foundation
import XCTest
@testable import Jazka

#if !os(Linux)
let database = CardDatabase.bundled(Bundle(for: Camera.self))
#else
/// On Linux only the card logic is tested, and the lists are read straight from the source folder.
let database: CardDatabase = {
    let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("App/Resources")
    func text(_ name: String) -> String { (try? String(contentsOf: folder.appendingPathComponent(name), encoding: .utf8)) ?? "" }
    return CardDatabase(sets: text("sets.txt"), cards: text("cards.txt"), han: text("han.txt"))
}()
#endif

/// Lines of text spread evenly down a card.
func lines(_ text: [(Double, String)]) -> [TextLine] {
    text.map { TextLine(text: $0.1, box: CGRect(x: 0.05, y: $0.0, width: 0.6, height: 0.03)) }
}

final class DatabaseTests: XCTestCase {
    func testEveryLanguageIsThere() {
        XCTAssertGreaterThan(database.cards.count, 51_000)
        XCTAssertGreaterThan(database.cards.filter { !$0.ja.isEmpty }.count, 24_000)
        XCTAssertGreaterThan(database.cards.filter { !$0.tw.isEmpty }.count, 13_000)
        XCTAssertGreaterThan(database.cards.filter { !$0.cn.isEmpty }.count, 800)
    }

    func testEveryCardHasItsOwnKey() {
        XCTAssertEqual(Set(database.cards.map { (database.set(of: $0).asian ? "a:" : "e:") + database.key($0) }).count, database.cards.count)
    }

    func testSetSize() {
        XCTAssertEqual(database.size(ofSet: "base1", language: .english), 102)
        XCTAssertGreaterThanOrEqual(database.size(ofSet: "SV2a", language: .japanese), 165)
        XCTAssertEqual(database.size(ofSet: "nothing", language: .english), 0)
    }

    func testNumbers() {
        XCTAssertEqual(CardNumber.normal("025"), "25")
        XCTAssertEqual(CardNumber.normal("TG05"), "tg5")
        XCTAssertEqual(CardNumber.normal("SWSH 284"), "swsh284")
        XCTAssertEqual(CardNumber.normal("000"), "0")
    }

    func testFoldingForgivesReadingErrors() {
        let f = database.folder
        XCTAssertEqual(f.fold("ピカチュウ"), f.fold("ピカチユウ"))
        XCTAssertEqual(f.fold("ニャース"), f.fold("二ャース"))
        XCTAssertEqual(f.fold("Flabébé"), "flabebe")
        XCTAssertEqual(f.fold("噴火龍"), f.fold("喷火龙"))
    }

    func testSearch() {
        XCTAssertEqual(database.search("Pikachu 58/102").first.map { database.set(of: $0).id }, "base1")
        XCTAssertTrue(database.search("ピカチュウ 025/165").contains { database.set(of: $0).id == "SV2a" })
        XCTAssertTrue(database.search("皮卡丘").contains { !$0.tw.isEmpty })
        XCTAssertTrue(database.search("").isEmpty)
    }

    /// Nearly every numbered card should be found again from its own name, number and total.
    func testRoundTrip() {
        let matcher = CardMatcher(database: database)
        for (language, floor) in [(Language.english, 0.97), (.japanese, 0.97), (.traditionalChinese, 0.97)] {
            let pool = database.cards.filter { c in
                let own = language == .english ? (database.set(of: c).asian ? "" : c.en) : language == .japanese ? c.ja : c.tw
                return !own.isEmpty && database.set(of: c).printed > 0 && c.local.allSatisfy(\.isNumber)
            }
            var right = 0, wrong: [String] = []; let sample = stride(from: 0, to: pool.count, by: max(1, pool.count / 400)).map { pool[$0] }
            for c in sample {
                let pad: (Double, String) = language == .english ? (0.6, "Discard an Energy from this card") : language == .japanese ? (0.6, "このポケモンについているエネルギーをトラッシュ") : (0.6, "選擇附於這隻寶可夢身上的能量丟棄")
                let read = CardRead(lines: lines([(0.05, c.name(language)), pad, (0.95, database.printedNumber(c))]), database: database)
                let m = matcher.match(read)
                // Some sets print two cards with the same name, number and total: naming either is right.
                if let b = m.best, b.name(language) == c.name(language), CardNumber.normal(b.local) == CardNumber.normal(c.local), database.set(of: b).printed == database.set(of: c).printed { right += 1 } else if wrong.count < 8 { wrong.append("\(database.set(of: c).id)-\(c.local) \(c.name(language))") }
            }
            let share = Double(right) / Double(sample.count)
            print("ROUNDTRIP \(language.rawValue) \(right)/\(sample.count) missed: \(wrong)")
            XCTAssertGreaterThan(share, floor, "\(language.rawValue): \(wrong)")
        }
    }
}

final class MatchingTests: XCTestCase {
    private func match(_ text: [(Double, String)]) -> CardMatch { CardMatcher(database: database).match(CardRead(lines: lines(text), database: database)) }

    func testEnglish() {
        let m = match([(0.04, "BASIC"), (0.05, "Pikachu HP 60"), (0.5, "NO. 0025 Mouse Pokémon HT: 1'4\""), (0.6, "Gnaw 20"), (0.9, "Illus. Mitsuhiro Arita"), (0.95, "MEW EN 025/165"), (0.97, "©2023 Pokémon/Nintendo/Creatures/GAME FREAK")])
        XCTAssertEqual(m.best.map { database.set(of: $0).id }, "sv03.5"); XCTAssertEqual(m.best?.local, "025"); XCTAssertTrue(m.sure); XCTAssertEqual(m.language, .english)
    }

    func testJapanese() {
        let m = match([(0.04, "たね"), (0.05, "ピカチュウ HP60"), (0.5, "No.0025 ねずみポケモン 高さ:0.4m"), (0.6, "じゅうでん"), (0.7, "ピカパンチ 50"), (0.95, "sv2a 025/165 C"), (0.97, "©2023 Pokémon/Nintendo/Creatures/GAME FREAK")])
        XCTAssertEqual(m.best.map { database.set(of: $0).id }, "SV2a"); XCTAssertEqual(m.best?.local, "025"); XCTAssertTrue(m.sure); XCTAssertEqual(m.language, .japanese)
    }

    func testTraditionalChinese() {
        let m = match([(0.04, "基礎"), (0.05, "皮卡丘 HP60"), (0.5, "No.0025 鼠寶可夢"), (0.6, "充電"), (0.62, "從自己的牌庫選擇1張能量卡"), (0.95, "sv2aF 025/165 C")])
        XCTAssertEqual(m.best.map { database.set(of: $0).id }, "SV2a"); XCTAssertTrue(m.sure); XCTAssertEqual(m.language, .traditionalChinese)
    }

    func testMisreadNameStillLands() {
        let m = match([(0.05, "Pikochu HP 60"), (0.6, "Gnaw 20"), (0.95, "025/165")])
        XCTAssertEqual(m.best?.en, "Pikachu"); XCTAssertEqual(m.best.map { database.set(of: $0).id }, "sv03.5")
    }

    func testTrainerGallery() {
        let card = database.cards.first { $0.local == "TG05" && !database.set(of: $0).asian }!
        let m = match([(0.05, card.en), (0.6, "text on the card"), (0.95, "TG05/TG30")])
        XCTAssertEqual(m.best?.local, "TG05"); XCTAssertEqual(m.best?.en, card.en)
    }

    func testJapanesePromo() {
        let card = database.cards.first { database.set(of: $0).id == "SV-P" && $0.kind == "P" && $0.ja.count >= 4 }!
        let m = match([(0.05, card.ja), (0.5, "このワザのダメージは"), (0.95, "\(card.local)/SV-P")])
        XCTAssertEqual(m.best.map { database.set(of: $0).id }, "SV-P"); XCTAssertEqual(m.best?.local, card.local)
    }

    func testOldCardWithoutNumberAsks() {
        let m = match([(0.05, "ピカチュウ 40 HP"), (0.5, "ねずみポケモン LV.12"), (0.6, "かじる 10"), (0.95, "LV.12 No.025")])
        XCTAssertNotNil(m.best); XCTAssertFalse(m.sure); XCTAssertFalse(m.others.isEmpty)
        XCTAssertEqual(m.best.map { database.set(of: $0).date.prefix(4) }, "1996") // the original 1996 set is offered first
    }

    func testYearIsRead() {
        let read = CardRead(lines: lines([(0.05, "Pikachu"), (0.95, "58/102"), (0.97, "©1995, 96, 98 Nintendo, Creatures, GAMEFREAK. ©1999 Wizards")]), database: database)
        XCTAssertEqual(read.year, 1999); XCTAssertEqual(read.number, "58")
        XCTAssertEqual(CardMatcher(database: database).match(read).best.map { database.set(of: $0).id }, "base1")
    }

    func testScanningOneLanguageOnly() {
        let read = CardRead(lines: lines([(0.05, "ピカチュウ HP60"), (0.6, "このワザのダメージは"), (0.95, "025/165")]), database: database)
        XCTAssertEqual(CardMatcher(database: database, languages: .japanese).match(read).best?.local, "025")
        XCTAssertNotEqual(CardMatcher(database: database, languages: .english).match(read).language, .japanese)
        let little = CardRead(lines: lines([(0.05, "HP60"), (0.5, "No.0025"), (0.95, "sv2a 025/165")]), database: database)
        let m = CardMatcher(database: database, languages: .japanese).match(little)
        XCTAssertEqual(m.best.map { database.set(of: $0).id }, "SV2a"); XCTAssertEqual(m.language, .japanese)
    }

    func testOtherTextIsNotACard() {
        let m = match([(0.1, "Weekly shopping"), (0.5, "Milk and bread"), (0.9, "Total 14")])
        XCTAssertFalse(m.sure)
    }
}

final class PriceTests: XCTestCase {
    func testTCGplayerFirst() {
        let json = #"{"pricing":{"cardmarket":{"unit":"EUR","trend":0.2,"idProduct":1},"tcgplayer":{"unit":"USD","updated":"x","normal":{"productId":7,"marketPrice":0.25},"reverse-holofoil":{"productId":7,"marketPrice":1.5}}},"variants_detailed":[{"type":"normal","size":"standard","pricing":{"tcgplayer":{"normal":{"productId":7,"marketPrice":0.25}}}},{"type":"reverse","size":"standard","foil":"masterball","pricing":{"tcgplayer":{"holofoil":{"productId":9,"marketPrice":40}}}}]}"#
        let p = PriceService.parse(Data(json.utf8))
        XCTAssertEqual(p.map(\.label), ["Normal", "Reverse holo", "Master Ball foil"]); XCTAssertEqual(p.map(\.amount), [0.25, 1.5, 40]); XCTAssertEqual(p.first?.currency, "USD")
    }

    func testCardmarketForJapanese() {
        let json = #"{"pricing":{"cardmarket":{"trend":3,"idProduct":1},"tcgplayer":null},"variants_detailed":[{"type":"normal","size":"standard","pricing":{"cardmarket":{"idProduct":1,"trend":3,"avg30":2.5}}},{"type":"reverse","foil":"pokeball","pricing":{"cardmarket":{"idProduct":2,"trend":400,"avg30":12}}},{"type":"normal","size":"jumbo","pricing":{"cardmarket":{"idProduct":3,"trend":99}}}]}"#
        let p = PriceService.parse(Data(json.utf8))
        XCTAssertEqual(p.map(\.label), ["Normal", "Poké Ball foil"]); XCTAssertEqual(p.map(\.amount), [3, 12]); XCTAssertEqual(p.first?.currency, "EUR")
    }

    func testNothingListed() {
        XCTAssertTrue(PriceService.parse(Data(#"{"pricing":{"cardmarket":null,"tcgplayer":null}}"#.utf8)).isEmpty)
        XCTAssertTrue(PriceService.parse(Data("oops".utf8)).isEmpty)
    }

    /// Asks the real services. Skipped when they cannot be reached, so a network hiccup does not fail the build.
    func testLivePrices() async throws {
        do {
            for (id, language) in [("base1-4", Language.english), ("SV2a-025", .japanese), ("SV2a-025", .traditionalChinese)] {
                let p = try await PriceService().printings(id: id, language: language)
                print("LIVE \(language.rawValue) \(id):", p.map { "\($0.label) \($0.amount) \($0.currency)" })
                XCTAssertFalse(p.isEmpty, "\(language.rawValue) \(id)")
            }
        } catch PriceError.offline { throw XCTSkip("Price service unreachable") }
        let rates = await ExchangeRates.latest()
        try XCTSkipIf(rates == nil, "Exchange rates unreachable")
        print("LIVE rates:", rates!.perDollar)
        XCTAssertTrue((1.0...2.2).contains(rates!.perDollar["AUD"]!))
    }
}
