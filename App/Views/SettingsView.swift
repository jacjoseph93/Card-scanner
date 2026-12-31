import SwiftUI
import UIKit

struct SettingsView: View {
    @Environment(CardCollection.self) private var collection
    @Environment(\.dismiss) private var dismiss
    @State private var export: ExportFile?

    private struct ExportFile: Identifiable { let url: URL; var id: URL { url } }
    private static let licences = Bundle.main.url(forResource: "licences", withExtension: "txt").flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""

    var body: some View {
        @Bindable var collection = collection
        NavigationStack {
            Form {
                Group {
                    Section {
                        Stepper(value: $collection.keepPrice, in: 1...500, step: collection.keepPrice < 20 ? 1 : 5) {
                            LabeledContent("Star cards worth", value: collection.keepPrice.formatted(.currency(code: collection.currency).precision(.fractionLength(0))) + "+")
                        }
                        Picker("Currency", selection: $collection.currency) { ForEach(ExchangeRates.currencies, id: \.self) { Text($0) } }
                    } footer: { Text("Cards at or above this price get a star, even when they look basic.") }
                    Section {
                        Picker("Cards I’m scanning", selection: $collection.scanLanguages) { ForEach(ScanLanguages.allCases, id: \.self) { Text($0.label) } }
                        Picker("A card I already have", selection: $collection.countRepeats) { Text("Don’t count twice").tag(false); Text("Add another copy").tag(true) }
                        Toggle("Vibrate when a card is read", isOn: $collection.buzz)
                    } header: { Text("Scanning") } footer: { Text("Picking one language is faster and more accurate for a pile that is all the same.") }
                    Section("Cards") {
                        Picker("Asian card names", selection: $collection.englishFirst) { Text("English first").tag(true); Text("As printed").tag(false) }
                        Toggle("Keep photos of my cards", isOn: $collection.keepPhotos)
                        Button("Export spreadsheet") { if let url = try? collection.exportFile() { export = ExportFile(url: url) } }.disabled(collection.entries.isEmpty)
                    }
                    Section("Prices") {
                        Text("Ungraded market prices from TCGplayer and Cardmarket, through the open TCGdex database. They are a guide, not an offer, and are refreshed once a day.").font(.subheadline)
                    }
                    Section {
                        Text("Cards are read on your phone. Photos and your list stay on it. Only the card’s ID goes out, to look up its price.").font(.subheadline)
                        if let url = URL(string: "https://github.com/jacjoseph93/Card-scanner/blob/main/PRIVACY.md") { Link("Privacy policy", destination: url) }
                        NavigationLink("Open data licences") {
                            ScrollView { Text(Self.licences).font(.footnote).frame(maxWidth: .infinity, alignment: .leading).padding() }.background(.black)
                        }
                    } header: { Text("Privacy") } footer: { Text("Unofficial. Not made, endorsed or supported by Nintendo, Creatures, GAME FREAK or The Pokémon Company.") }
                }
                .listRowBackground(Color(hex: 0x1D1729))
            }
            .scrollContentBackground(.hidden).background(.black).tint(Theme.purple)
            .navigationTitle("Settings").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .sheet(item: $export) { ShareSheet(url: $0.url).presentationDetents([.medium, .large]) }
        }
        .preferredColorScheme(.dark)
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: [url], applicationActivities: nil) }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

struct SearchView: View {
    let database: CardDatabase
    let title: String
    let choose: (Card, Language) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var results: [Card] = []

    var body: some View {
        NavigationStack {
            List(results, id: \.index) { card in
                Button { choose(card, language(card)); dismiss() } label: { CardRow(card: card, language: language(card), database: database) }.foregroundStyle(Theme.ink)
                    .listRowBackground(Color(hex: 0x1D1729))
            }
            .overlay {
                if results.isEmpty {
                    Text(text.count < 2 ? "Try a name and number, like Gengar 94, or 136/189. Japanese and Chinese names work too." : "No card matches. Try just the name.")
                        .foregroundStyle(Theme.soft).multilineTextAlignment(.center).padding(32)
                }
            }
            .scrollContentBackground(.hidden).background(.black)
            .searchable(text: $text, placement: .navigationBarDrawer(displayMode: .always), prompt: "Name or number")
            .autocorrectionDisabled()
            .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .task(id: text) {
                try? await Task.sleep(for: .milliseconds(200)); guard !Task.isCancelled else { return }
                let query = text, database = database
                let found = query.trimmingCharacters(in: .whitespaces).count < 2 ? [] : await Task.detached { database.search(query) }.value
                if !Task.isCancelled { results = found }
            }
        }
        .preferredColorScheme(.dark).tint(Theme.lilac)
    }

    private func language(_ card: Card) -> Language {
        !database.set(of: card).asian ? .english : !card.ja.isEmpty ? .japanese : !card.tw.isEmpty ? .traditionalChinese : .simplifiedChinese
    }
}
