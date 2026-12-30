import CoreGraphics
import CoreVideo
import Foundation
import Vision

/// Reads the text on a card, on the phone itself. Nothing is uploaded.
enum TextRecognizer {
    /// Each script has its own reading model, and the first language in the list picks it.
    static func languages(for script: Script) -> [String] {
        switch script {
        case .latin: ["en-US"]
        case .kana: ["ja-JP", "en-US"]
        case .han: ["zh-Hant", "zh-Hans", "en-US"]
        }
    }

    /// `region` is 0 to 1 with the origin at the top left. Boxes come back relative to that region.
    static func read(_ handler: VNImageRequestHandler, script: Script, region: CGRect = CGRect(x: 0, y: 0, width: 1, height: 1)) -> [TextLine] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false // names and set numbers are not dictionary words
        request.recognitionLanguages = languages(for: script)
        request.minimumTextHeight = 0.008
        request.regionOfInterest = CGRect(x: region.minX, y: 1 - region.maxY, width: region.width, height: region.height)
        try? handler.perform([request])
        return (request.results ?? []).compactMap { o in
            guard let best = o.topCandidates(1).first, best.confidence > 0.2 else { return nil }
            let b = o.boundingBox
            return TextLine(text: best.string, box: CGRect(x: b.minX, y: 1 - b.maxY, width: b.width, height: b.height))
        }
    }

    /// Reads a still picture, trying each script until one gives a definite card.
    static func identify(_ image: CGImage, matcher: CardMatcher) -> (read: CardRead, match: CardMatch)? {
        let handler = VNImageRequestHandler(cgImage: image)
        var best: (read: CardRead, match: CardMatch)?
        for script in [Script.kana, .latin, .han] {
            let read = CardRead(lines: Self.read(handler, script: script), database: matcher.database)
            guard read.hasSomething else { continue }
            let match = matcher.match(read)
            if match.sure { return (read, match) }
            if best == nil || (best?.match.best == nil && match.best != nil) { best = (read, match) }
        }
        return best
    }
}
