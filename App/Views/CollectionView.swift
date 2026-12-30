import SwiftUI

struct CollectionView: View {
    let database: CardDatabase
    let startScanning: () -> Void
    @Environment(CardCollection.self) private var collection
    @State private var search = ""
    @State private var keepersOnly = false
    @AppStorage("sort") private var sort = Sort.newest
    @State private var showSettings = false
    @State private var path = NavigationPath()
    @State private var export: ExportFile?

    enum Sort: String, CaseIterable { case newest = "Newest", value = "Value", name = "Name", set = "Set" }
    struct ExportFile: Identifiable { let url: URL; var id: URL { url } }

    private var shown: [Entry] {
        let q = search.lowercased().trimmingCharacters(in: .whitespaces)
        let list = collection.entries.filter { e in
            (!keepersOnly || collection.isKeeper(e)) && (q.isEmpty || [e.name, e.english, e.setName, e.number].contains { $0.lowercased().contains(q) })
        }
        switch sort {
        case .newest: return list.sorted { $0.added > $1.added }
        case .value: return list.sorted { (collection.value($0) ?? -1) > (collection.value($1) ?? -1) }
        case .name: return list.sorted { ($0.english.isEmpty ? $0.name : $0.english) < ($1.english.isEmpty ? $1.name : $1.english) }
        case .set: return list.sorted { ($0.setName, $0.number) < ($1.setName, $1.number) }
        }
    }

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if collection.entries.isEmpty { empty } else { list }
            }
            .background(Theme.background).foregroundStyle(Theme.ink)
            .navigationTitle("My cards")
            .toolbarBackground(Theme.background, for: .navigationBar)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if !collection.entries.isEmpty {
                        Menu {
                            Picker("Sort by", selection: $sort) { ForEach(Sort.allCases, id: \.self) { Text($0.rawValue) } }
                            Button("Export spreadsheet", systemImage: "square.and.arrow.up") { if let url = try? collection.exportFile() { export = ExportFile(url: url) } }
                        } label: { Label("Sort and export", systemImage: "arrow.up.arrow.down") }
                    }
                    Button("Settings", systemImage: "gearshape") { showSettings = true }
                }
            }
            .navigationDestination(for: String.self) { DetailView(id: $0) }
            .sheet(isPresented: $showSettings) { SettingsView() }
            .sheet(item: $export) { ShareSheet(url: $0.url).presentationDetents([.medium, .large]) }
            .onAppear {
                #if DEBUG
                if Demo.mode == "detail", path.isEmpty, let first = collection.entries.first { path.append(first.id) }
                #endif
            }
        }
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("No cards yet").font(.title2.bold())
            Text("Scan a card and it lands here with its price.")
            Button("Start scanning", action: startScanning).buttonStyle(MainButton())
        }
        .padding(24).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var list: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(collection.money(collection.total)).font(.largeTitle.bold().monospacedDigit())
                        Spacer()
                        Text("\(collection.count) card\(collection.count == 1 ? "" : "s")").font(.headline)
                    }
                    Picker("Show", selection: $keepersOnly) {
                        Text("All").tag(false)
                        Text("Worth keeping (\(collection.entries.filter { collection.isKeeper($0) }.count))").tag(true)
                    }
                    .pickerStyle(.segmented)
                }
                .listRowBackground(Color.clear).listRowInsets(EdgeInsets(top: 0, leading: 4, bottom: 4, trailing: 4))
            }
            Section {
                ForEach(shown) { entry in
                    NavigationLink(value: entry.id) { EntryRow(entry: entry) }.listRowBackground(Theme.panel)
                        .swipeActions { Button("Delete", role: .destructive) { collection.remove(entry.id) } }
                }
                if shown.isEmpty {
                    Text(keepersOnly && search.isEmpty ? "Nothing at \(collection.money(collection.keepPrice)) or more yet. You can change that amount in Settings." : "No card matches.").foregroundStyle(Theme.soft).listRowBackground(Theme.panel)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .searchable(text: $search, prompt: "Search your cards")
        .refreshable { await collection.refreshPrices(force: true) }
    }
}

struct EntryRow: View {
    let entry: Entry
    @Environment(CardCollection.self) private var collection

    var body: some View {
        HStack(spacing: 12) {
            CardThumb(entry: entry, width: 42)
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.quantity > 1 ? "\(entry.name) ×\(entry.quantity)" : entry.name).font(.body.weight(.semibold))
                Text([entry.english, entry.setName, entry.number].filter { !$0.isEmpty }.joined(separator: " · ")).font(.footnote).foregroundStyle(Theme.soft).lineLimit(2)
            }
            Spacer(minLength: 4)
            HStack(spacing: 5) {
                if collection.isKeeper(entry) { Image(systemName: "star.fill").font(.caption).foregroundStyle(Theme.red).accessibilityLabel("Worth keeping") }
                PriceText(entry: entry, font: .body.bold())
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct DetailView: View {
    let id: String
    @Environment(CardCollection.self) private var collection
    @Environment(\.dismiss) private var dismiss
    @State private var confirming = false

    private static let ebay = ["AUD": "com.au", "GBP": "co.uk", "CAD": "ca", "EUR": "de", "HKD": "com.hk", "SGD": "com.sg"]

    var body: some View {
        if let entry = collection[id] {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HStack(alignment: .top, spacing: 16) {
                        CardThumb(entry: entry, width: 120)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(entry.name).font(.title.bold())
                            if !entry.english.isEmpty { Text(entry.english).font(.headline) }
                            if !entry.setName.isEmpty { Text(entry.setName) }
                            Text(entry.number).monospacedDigit()
                            Text([entry.rarity, entry.language.label].filter { !$0.isEmpty }.joined(separator: ", ")).foregroundStyle(Theme.soft)
                        }
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        PriceText(entry: entry, font: .system(.largeTitle, weight: .bold))
                        Text(priceNote(entry)).font(.footnote).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
                        KeepBanner(entry: entry)
                        PrintingPicker(entry: entry)
                    }
                    HStack(spacing: 10) {
                        QuantityStepper(entry: entry)
                        if entry.cardID != nil { Button("Update price") { collection.updatePrice(id, force: true) }.buttonStyle(LineButton()) }
                    }
                    if let url = soldLink(entry) { Link(destination: url) { Label("See what it sold for on eBay", systemImage: "arrow.up.right") }.font(.body.weight(.semibold)).frame(minHeight: 44) }
                    Button("Remove from my cards", role: .destructive) { confirming = true }.foregroundStyle(Theme.red).frame(minHeight: 44)
                }
                .padding(18).frame(maxWidth: .infinity, alignment: .leading).background(Theme.panel, in: .rect(cornerRadius: 22)).padding(12)
            }
            .background(Theme.background).foregroundStyle(Theme.ink).navigationBarTitleDisplayMode(.inline)
            .confirmationDialog("Remove \(entry.name)?", isPresented: $confirming, titleVisibility: .visible) {
                Button("Remove", role: .destructive) { dismiss(); collection.remove(id) }
            }
        } else {
            Theme.background.ignoresSafeArea()
        }
    }

    private func priceNote(_ e: Entry) -> String {
        guard let p = e.printing else {
            return e.cardID == nil ? "This card is not in the database, so there is no price to look up." : "No market price is listed for this exact card."
        }
        let when = e.priced.map { ", checked \($0.formatted(.relative(presentation: .named)))" } ?? ""
        let chinese = (e.language == .traditionalChinese || e.language == .simplifiedChinese) && p.source == "Cardmarket" ? " Based on Asian printings together, so a Chinese copy can sell for less." : ""
        return "\(p.label), ungraded. \(p.source) market price\(when).\(chinese)"
    }

    private func soldLink(_ e: Entry) -> URL? {
        var c = URLComponents(string: "https://www.ebay.\(Self.ebay[collection.currency] ?? "com")/sch/i.html")
        let words = ["Pokemon", e.english.isEmpty ? e.name : e.english, e.number, e.language == .english ? "" : e.language == .japanese ? "Japanese" : "Chinese"]
        c?.queryItems = [URLQueryItem(name: "_nkw", value: words.filter { !$0.isEmpty }.joined(separator: " ")), URLQueryItem(name: "LH_Sold", value: "1"), URLQueryItem(name: "LH_Complete", value: "1")]
        return c?.url
    }
}

struct SettingsView: View {
    private static let licences = Bundle.main.url(forResource: "licences", withExtension: "txt").flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
    @Environment(CardCollection.self) private var collection
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        @Bindable var collection = collection
        NavigationStack {
            Form {
                Group {
                Section {
                    Picker("Currency", selection: $collection.currency) { ForEach(ExchangeRates.currencies, id: \.self) { Text($0) } }
                    Stepper(value: $collection.keepPrice, in: 1...500, step: collection.keepPrice < 20 ? 1 : 5) {
                        LabeledContent("Flag cards worth", value: collection.keepPrice.formatted(.currency(code: collection.currency).precision(.fractionLength(0))))
                    }
                } footer: { Text("Cards at or above this price are marked as worth keeping, even when they look basic.") }
                Section("Prices") {
                    Text("Ungraded market prices from TCGplayer and Cardmarket, through the open TCGdex database. They are a guide, not an offer, and are refreshed once a day.")
                }
                Section("Privacy") {
                    Text("Cards are read on your phone. Photos and your list stay on it. Only the card’s ID goes out, to look up its price.")
                    if let url = URL(string: "https://github.com/jacjoseph93/Card-scanner/blob/main/PRIVACY.md") { Link("Privacy policy", destination: url) }
                }
                Section {
                    NavigationLink("Open data licences") {
                        ScrollView { Text(Self.licences).font(.footnote).frame(maxWidth: .infinity, alignment: .leading).padding() }.background(Theme.background).foregroundStyle(Theme.ink)
                    }
                } footer: { Text("Unofficial. Not made, endorsed or supported by Nintendo, Creatures, GAME FREAK or The Pokémon Company.") }
                }
                .listRowBackground(Theme.panel)
            }
            .scrollContentBackground(.hidden).background(Theme.background).foregroundStyle(Theme.ink)
            .navigationTitle("Settings").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: [url], applicationActivities: nil) }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
