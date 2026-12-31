import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Observation
import UIKit

/// A card you own.
struct Entry: Codable, Identifiable, Equatable {
    var id: String              // "ja:SV2a-025"
    var cardID: String?         // nil when the card is not in the database
    var hasPrices = false       // whether the price service knows it
    var language: Language
    var name: String
    var english: String         // English name, when the printed one is in another language
    var setID: String
    var setName: String
    var series: String
    var released: String        // "2023-06-16"
    var number: String
    var rarity: String
    var type: String            // energy type letter
    var quantity = 1
    var added = Date.now
    var printings: [Printing] = []
    var chosen = 0
    var priced: Date?

    var printing: Printing? { printings.indices.contains(chosen) ? printings[chosen] : printings.first }
    var looksBasic: Bool { ["Common", "Uncommon", "Rare"].contains(rarity) }
    var isShiny: Bool { !rarity.isEmpty && !looksBasic }
    var setKey: String { "\(language.rawValue):\(setID)" }
    var shortNumber: String { number.split(separator: "/").first.map(String.init) ?? "" }

    init(card: Card, language: Language, database: CardDatabase) {
        let set = database.set(of: card), key = database.key(card)
        id = "\(language.rawValue):\(key)"; cardID = key; hasPrices = card.hasPrices; self.language = language
        name = card.name(language); english = language == .english || card.en == card.name(language) ? "" : card.en
        setID = set.id; setName = set.name(language); series = set.series; released = set.date
        number = database.printedNumber(card); rarity = card.rarity; type = card.type
    }

    /// A nameless cover, for the empty collection.
    init(blank type: String) { self.init(unlisted: "", english: "", number: "", language: .english); self.type = type; id = "blank" + type; rarity = "Shiny" }

    /// A card that could be read but is not in the database.
    init(unlisted name: String, english: String, number: String, language: Language) {
        id = "x:\(language.rawValue):\(name):\(number)"; cardID = nil; self.language = language
        self.name = name; self.english = english; setID = "?"; setName = "Set not known"; series = "Other"; released = ""; self.number = number; rarity = ""; type = ""
    }
}

enum ScanLanguages: String, CaseIterable {
    case all, english, japanese, chinese
    var label: String { ["all": "All", "english": "English", "japanese": "Japanese", "chinese": "Chinese"][rawValue]! }
}

enum PriceState { case looking, unlisted, offline }

@MainActor @Observable
final class CardCollection {
    private(set) var entries: [Entry] = []
    private(set) var priceStates: [String: PriceState] = [:]
    private(set) var rates = ExchangeRates()
    var currency: String { didSet { defaults.set(currency, forKey: "currency") } }
    var keepPrice: Double { didSet { defaults.set(keepPrice, forKey: "keepPrice") } }
    var scanLanguages: ScanLanguages { didSet { defaults.set(scanLanguages.rawValue, forKey: "scanLanguages") } }
    /// Scanning a card you already have adds a copy, instead of leaving the count alone.
    var countRepeats: Bool { didSet { defaults.set(countRepeats, forKey: "countRepeats") } }
    var englishFirst: Bool { didSet { defaults.set(englishFirst, forKey: "englishFirst") } }
    var buzz: Bool { didSet { defaults.set(buzz, forKey: "buzz") } }
    var keepPhotos: Bool { didSet { defaults.set(keepPhotos, forKey: "keepPhotos") } }

    @ObservationIgnored private let folder: URL
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let prices: PriceService
    @ObservationIgnored private var saving: Task<Void, Never>?
    @ObservationIgnored private let photos = NSCache<NSString, UIImage>()

    private struct Saved: Codable { var entries: [Entry]; var rates: ExchangeRates }

    init(folder: URL? = nil, defaults: UserDefaults = .standard, prices: PriceService = PriceService()) {
        self.folder = folder ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appending(path: "CardCollection", directoryHint: .isDirectory)
        self.defaults = defaults; self.prices = prices
        let local = Locale.current.currency?.identifier ?? "AUD"
        currency = defaults.string(forKey: "currency") ?? (ExchangeRates.currencies.contains(local) ? local : "USD")
        keepPrice = defaults.object(forKey: "keepPrice") as? Double ?? 5
        scanLanguages = defaults.string(forKey: "scanLanguages").flatMap(ScanLanguages.init) ?? .all
        countRepeats = defaults.object(forKey: "countRepeats") as? Bool ?? false
        englishFirst = defaults.object(forKey: "englishFirst") as? Bool ?? true
        buzz = defaults.object(forKey: "buzz") as? Bool ?? true
        keepPhotos = defaults.object(forKey: "keepPhotos") as? Bool ?? true
        try? FileManager.default.createDirectory(at: self.folder.appending(path: "photos"), withIntermediateDirectories: true)
        if let data = try? Data(contentsOf: file), let saved = try? JSONDecoder().decode(Saved.self, from: data) { entries = saved.entries; rates = saved.rates }
    }

    private var file: URL { folder.appending(path: "cards.json") }
    private func photoFile(_ id: String) -> URL {
        folder.appending(path: "photos/" + id.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) && $0.isASCII ? String($0) : "_\(String($0.value, radix: 16))" }.joined() + ".jpg")
    }

    // MARK: Changing the list

    subscript(id: String) -> Entry? { entries.first { $0.id == id } }

    /// Adds a card, or leaves it alone if it is already there. Returns true when it is new.
    @discardableResult
    func add(_ entry: Entry, photo: UIImage? = nil) -> Bool {
        if let photo, keepPhotos { setPhoto(photo, for: entry.id) }
        if let old = self[entry.id] {
            if countRepeats { setQuantity(old.quantity + 1, for: old.id) }
            updatePrice(entry.id); return false
        }
        entries.insert(entry, at: 0); save(); updatePrice(entry.id)
        return true
    }

    func setQuantity(_ quantity: Int, for id: String) {
        guard quantity > 0 else { return remove(id) }
        change(id) { $0.quantity = quantity }
    }

    func choosePrinting(_ index: Int, for id: String) { change(id) { $0.chosen = index } }

    func remove(_ id: String) {
        entries.removeAll { $0.id == id }; save()
        photos.removeObject(forKey: NSString(string: id)); try? FileManager.default.removeItem(at: photoFile(id))
    }

    private func change(_ id: String, _ edit: (inout Entry) -> Void) {
        guard let i = entries.firstIndex(where: { $0.id == id }) else { return }
        edit(&entries[i]); save()
    }

    private func save() {
        saving?.cancel()
        saving = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            if !Task.isCancelled { self?.saveNow() }
        }
    }

    func saveNow() {
        guard let data = try? JSONEncoder().encode(Saved(entries: entries, rates: rates)) else { return }
        try? data.write(to: file, options: .atomic)
    }

    // MARK: Photos

    private func setPhoto(_ image: UIImage, for id: String) {
        photos.setObject(image, forKey: NSString(string: id))
        try? image.jpegData(compressionQuality: 0.8)?.write(to: photoFile(id), options: .atomic)
    }

    func photo(_ id: String) -> UIImage? {
        if let known = photos.object(forKey: NSString(string: id)) { return known }
        guard let image = UIImage(contentsOfFile: photoFile(id).path) else { return nil }
        photos.setObject(image, forKey: NSString(string: id))
        return image
    }

    // MARK: Prices

    func updatePrice(_ id: String, force: Bool = false) {
        guard let entry = self[id], priceStates[id] != .looking else { return }
        guard entry.hasPrices, let cardID = entry.cardID else { priceStates[id] = .unlisted; return }
        if !force, let priced = entry.priced, Date.now.timeIntervalSince(priced) < 86_400 { return }
        priceStates[id] = .looking
        Task {
            do {
                let found = try await prices.printings(id: cardID, language: entry.language)
                let old = self[id]?.printing?.label
                change(id) {
                    if !found.isEmpty { $0.printings = found; $0.chosen = found.firstIndex { $0.label == old } ?? 0 }
                    $0.priced = .now
                }
                priceStates[id] = found.isEmpty ? PriceState.unlisted : nil
            } catch PriceError.notListed { priceStates[id] = PriceState.unlisted }
            catch { priceStates[id] = .offline }
        }
    }

    /// Refreshes anything older than a day, a few at a time so the free price service is not flooded.
    func refreshPrices(force: Bool = false) async {
        if force || !rates.isFresh, let fresh = await ExchangeRates.latest() { rates = fresh; save() }
        for id in entries.map(\.id) {
            updatePrice(id, force: force)
            if priceStates[id] == .looking { try? await Task.sleep(for: .milliseconds(150)) }
            if Task.isCancelled { return }
        }
    }

    /// The name to lead with, and the other one to show under it.
    func title(_ entry: Entry) -> String { englishFirst && !entry.english.isEmpty ? entry.english : entry.name }
    func secondName(_ entry: Entry) -> String { entry.english.isEmpty ? "" : englishFirst ? entry.name : entry.english }

    func value(_ printing: Printing?) -> Double? { printing.map { rates.convert($0.amount, from: $0.currency, to: currency) } }
    func value(_ entry: Entry) -> Double? { value(entry.printing) }
    func isKeeper(_ entry: Entry) -> Bool { (value(entry) ?? 0) >= keepPrice }

    /// Another version of the same card that is worth keeping when the chosen one is not.
    func hiddenKeeper(_ entry: Entry) -> Printing? {
        guard !isKeeper(entry) else { return nil }
        return entry.printings.filter { (value($0) ?? 0) >= keepPrice }.min { $0.amount < $1.amount }
    }

    func total(_ list: [Entry]) -> Double { list.reduce(0) { $0 + (value($1) ?? 0) * Double($1.quantity) } }
    var total: Double { total(entries) }
    var count: Int { entries.reduce(0) { $0 + $1.quantity } }

    func money(_ amount: Double) -> String {
        amount.formatted(.currency(code: currency).precision(.fractionLength(currency == "JPY" || amount >= 1000 ? 0 : 2)))
    }

    // MARK: Export

    func csv() -> String {
        func cell(_ v: String) -> String {
            let safe = v.first.map { "=+-@".contains($0) } == true ? "'" + v : v // stops a spreadsheet running it as a formula
            return "\"" + safe.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        let head = ["Quantity", "Name", "English name", "Set", "Number", "Rarity", "Language", "Version", "Price each (\(currency))", "Price source", "Price checked"]
        let rows: [[String]] = entries.map { e -> [String] in
            let price = value(e).map { String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), $0) } ?? ""
            let checked = e.priced.map { $0.formatted(.iso8601.year().month().day()) } ?? ""
            return [String(e.quantity), e.name, e.english, e.setName, e.number, e.rarity, e.language.label, e.printing?.label ?? "", price, e.printing?.source ?? "", checked]
        }
        return "\u{FEFF}" + ([head] + rows).map { $0.map(cell).joined(separator: ",") }.joined(separator: "\r\n")
    }

    func exportFile() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "jazka-cards.csv")
        try Data(csv().utf8).write(to: url, options: .atomic)
        return url
    }
}
