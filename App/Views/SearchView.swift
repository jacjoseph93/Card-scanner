import SwiftUI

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
                Button { choose(card, language(card)); dismiss() } label: { CardRow(card: card, language: language(card), database: database) }
                    .listRowBackground(Theme.panel)
            }
            .overlay {
                if results.isEmpty {
                    Text(text.count < 2 ? "Try a name and number, like Gengar 94, or 136/189. Japanese and Chinese names work too." : "No card matches. Try just the name.")
                        .foregroundStyle(Theme.soft).multilineTextAlignment(.center).padding(32)
                }
            }
            .scrollContentBackground(.hidden).background(Theme.background).foregroundStyle(Theme.ink)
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
    }

    private func language(_ card: Card) -> Language {
        !database.set(of: card).asian ? .english : !card.ja.isEmpty ? .japanese : !card.tw.isEmpty ? .traditionalChinese : .simplifiedChinese
    }
}
