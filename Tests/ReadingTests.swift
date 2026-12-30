#if !os(Linux)
import UIKit
import XCTest
@testable import CardScanner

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
#endif
