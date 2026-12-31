import SwiftUI

/// What the full-screen viewer swipes through.
struct Playlist: Identifiable {
    let id = UUID()
    let title: String
    let ids: [String]
    let start: String
}

struct ViewerView: View {
    let list: Playlist
    @Environment(CardCollection.self) private var collection
    @Environment(\.dismiss) private var dismiss
    @State private var shown: String

    init(list: Playlist) { self.list = list; _shown = State(initialValue: list.start) }

    private var ids: [String] { list.ids.filter { collection[$0] != nil } }
    private var index: Int { ids.firstIndex(of: shown) ?? 0 }

    var body: some View {
        GeometryReader { space in
            let width = min(space.size.width * 0.72, space.size.height * 0.5 * 63 / 88, 340)
            ScrollView {
                VStack(spacing: 0) {
                    HStack {
                        Button { dismiss() } label: { RoundIcon(name: "chevron.down") }.accessibilityLabel("Close")
                        Spacer()
                        Text(list.title).font(.subheadline.weight(.semibold))
                        Spacer()
                        Color.clear.frame(width: 44, height: 44)
                    }
                    .padding(.horizontal, 16).padding(.top, 8)
                    TabView(selection: $shown) {
                        ForEach(ids, id: \.self) { id in
                            if let entry = collection[id] { Standing(entry: entry, width: width).padding(.top, 14).frame(maxHeight: .infinity, alignment: .top).tag(id) }
                        }
                    }
                    .tabViewStyle(.page(indexDisplayMode: .never)).frame(height: width * 88 / 63 + width * 0.34)
                    if let entry = collection[shown] {
                        VStack(spacing: 12) {
                            heading(entry)
                            if ids.count > 1 {
                                Scrubber(count: ids.count, index: Binding(get: { index }, set: { if ids.indices.contains($0) { shown = ids[$0] } }))
                                Text("\(index + 1) of \(ids.count)").font(.footnote.monospacedDigit()).foregroundStyle(.white.opacity(0.72)).padding(.top, -10)
                            }
                            CardInfo(entry: entry, removed: leave)
                        }
                        .padding(.horizontal, 20).padding(.bottom, 40)
                    }
                }
            }
        }
        .foregroundStyle(Theme.ink)
        .background { RadialGradient(colors: [Color(hex: 0x4A2496), Color(hex: 0x1A0C38), .black], center: UnitPoint(x: 0.5, y: 0.28), startRadius: 0, endRadius: 460).ignoresSafeArea() }
        .preferredColorScheme(.dark)
    }

    private func heading(_ entry: Entry) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(collection.title(entry)).font(.title.bold())
            Text([collection.secondName(entry), entry.setName, entry.number].filter { !$0.isEmpty }.joined(separator: ", ")).font(.subheadline).foregroundStyle(.white.opacity(0.72))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Moves to a neighbour before the shown card is removed.
    private func leave() {
        let left = ids.filter { $0 != shown }
        if left.isEmpty { dismiss() } else { shown = left[min(index, left.count - 1)] }
    }
}
