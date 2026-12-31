import Foundation
import Observation
import UIKit

/// What one camera frame said.
struct FrameReading {
    var read: CardRead
    var match: CardMatch
    var photo: UIImage?
}

/// Turns a stream of readings into cards in the list.
@MainActor @Observable
final class ScanModel {
    /// A card that needs a decision from you: several printings fit, or none does.
    struct Question: Identifiable {
        let id = UUID()
        var options: [Card]
        var language: Language
        var read: CardRead
        var photo: UIImage?
    }

    private(set) var currentID: String?
    private(set) var isNew = false
    var question: Question?
    private(set) var hint = ScanModel.idle
    private(set) var isImporting = false

    static let idle = "Hold a card in the frame"

    @ObservationIgnored let database: CardDatabase
    @ObservationIgnored let collection: CardCollection
    @ObservationIgnored private var candidate: (id: String, count: Int)?
    @ObservationIgnored private var unsure = 0
    @ObservationIgnored private var strays = 0
    @ObservationIgnored private var settled: String?      // the card still in front of the camera
    @ObservationIgnored private var lastSeen = Date.distantPast
    @ObservationIgnored private var dismissed: String?    // the question you closed, so it does not pop straight back
    @ObservationIgnored private var waiting: [Question] = []

    init(database: CardDatabase, collection: CardCollection) { self.database = database; self.collection = collection }

    // MARK: Live camera

    func receive(_ reading: FrameReading?, now: Date = .now) {
        guard question == nil, !isImporting else { return }
        guard let reading else {
            if now.timeIntervalSince(lastSeen) > 1 { settled = nil; dismissed = nil; candidate = nil; unsure = 0 }
            if now.timeIntervalSince(lastSeen) > 2.5 { hint = Self.idle }
            return
        }
        lastSeen = now
        if reading.match.sure, let card = reading.match.best {
            let entry = Entry(card: card, language: reading.match.language, database: database)
            unsure = 0; strays = 0
            if settled == entry.id { return }
            // Two frames have to agree before a card goes in the list.
            let agreeing = candidate?.id == entry.id ? (candidate?.count ?? 0) + 1 : 1
            candidate = (id: entry.id, count: agreeing)
            hint = "Reading"
            if agreeing >= 2 { settled = entry.id; accept(entry, photo: reading.photo) }
            return
        }
        if settled != nil {
            // Usually the same card at a bad angle. If it keeps up, it is a different card.
            if let best = reading.match.best, isSettled(best) { strays = 0; return }
            strays += 1; if strays < 5 { return }
            settled = nil
        }
        unsure += 1
        hint = unsure < 4 ? "Hold still" : "Fill the frame and avoid glare"
        let key = reading.read.printedNumber + (reading.read.nameLines.first ?? "")
        if unsure >= 8, reading.read.number != nil || reading.match.best != nil, key != dismissed {
            unsure = 0; dismissed = key; ask(reading.read, reading.match, photo: reading.photo)
        }
    }

    private func isSettled(_ card: Card) -> Bool { settled?.hasSuffix(":" + database.key(card)) ?? false }

    private func accept(_ entry: Entry, photo: UIImage?) {
        candidate = nil
        isNew = collection.add(entry, photo: photo); currentID = entry.id
        hint = isNew ? "Added. Next card" : collection.countRepeats ? "Another copy added" : "Already in your list"
        if collection.buzz { UINotificationFeedbackGenerator().notificationOccurred(isNew || collection.countRepeats ? .success : .warning) }
    }

    // MARK: Questions

    private func ask(_ read: CardRead, _ match: CardMatch, photo: UIImage?) {
        let q = Question(options: ([match.best].compactMap { $0 } + match.others).prefix(6).map { $0 }, language: match.language, read: read, photo: photo)
        if question == nil { question = q } else { waiting.append(q) }
    }

    func answer(_ card: Card) {
        guard let q = question else { return }
        let language: Language = database.set(of: card).asian ? (q.language == .english ? .japanese : q.language) : .english
        close(); let entry = Entry(card: card, language: language, database: database); settled = entry.id; lastSeen = .now
        accept(entry, photo: q.photo)
    }

    /// Keeps a card that is not in the database, with what was read off it.
    func saveUnlisted() {
        guard let q = question else { return }
        let sameSpecies = q.read.dex.flatMap { database.byDex[$0] } ?? []
        let english = sameSpecies.map { database.cards[$0] }.first { !database.set(of: $0).asian }?.en ?? ""
        let name = q.read.rawName.isEmpty ? "Unknown card" : q.read.rawName
        close(); accept(Entry(unlisted: name, english: q.language == .english ? "" : english, number: q.read.printedNumber, language: q.language), photo: q.photo)
    }

    func close() { question = waiting.isEmpty ? nil : waiting.removeFirst(); unsure = 0; candidate = nil }

    func add(_ card: Card, language: Language) { accept(Entry(card: card, language: language, database: database), photo: nil) }

    /// Replaces a card that was read wrongly.
    func replaceCurrent(with card: Card) {
        guard let id = currentID, let old = collection[id] else { return }
        let language: Language = database.set(of: card).asian ? (old.language == .english ? .japanese : old.language) : .english
        let photo = collection.photo(id); collection.remove(id)
        let entry = Entry(card: card, language: language, database: database); settled = entry.id
        accept(entry, photo: photo)
    }

    // MARK: Photos

    func importPhotos(_ images: [UIImage]) async {
        isImporting = true; defer { isImporting = false }
        let matcher = CardMatcher(database: database, languages: collection.scanLanguages); var missed = 0
        for (i, image) in images.enumerated() {
            hint = images.count > 1 ? "Reading photo \(i + 1) of \(images.count)" : "Reading photo"
            let result = await Task.detached(priority: .userInitiated) { () -> (CardRead, CardMatch, UIImage)? in
                let small = image.fitted(to: 2200)
                guard let cg = small.cgImage, let r = TextRecognizer.identify(cg, matcher: matcher) else { return nil }
                return (r.read, r.match, small.fitted(to: 560))
            }.value
            guard let (read, match, photo) = result else { missed += 1; continue }
            if match.sure, let card = match.best { accept(Entry(card: card, language: match.language, database: database), photo: photo) }
            else { ask(read, match, photo: photo) }
        }
        if missed > 0 { hint = missed == images.count ? "No card could be read in that photo" : "\(missed) photo\(missed == 1 ? "" : "s") could not be read" }
    }

    #if DEBUG
    func demo(current: String?, question: Question?) { currentID = current; isNew = true; self.question = question; hint = "Added. Next card" }
    #endif
}

extension UIImage {
    /// Upright, and no longer than `side` on its longest edge.
    func fitted(to side: CGFloat) -> UIImage {
        let scale = min(1, side / max(size.width, size.height)), target = CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
        let format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = true
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in draw(in: CGRect(origin: .zero, size: target)) }
    }
}
