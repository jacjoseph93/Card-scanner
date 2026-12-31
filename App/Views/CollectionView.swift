import SwiftUI

/// A set or a series, with the cards you own from it.
struct Album: Identifiable {
    let id: String
    let name: String, series: String, date: String
    let entries: [Entry]
    let sets: Int
}

struct CollectionView: View {
    let database: CardDatabase
    let isShowing: Bool
    let startScanning: () -> Void
    @Environment(CardCollection.self) private var collection
    @AppStorage("browse") private var browse = Browse.cards
    @AppStorage("sort") private var sort = Sort.recent
    @State private var keepersOnly = false
    @State private var search = ""
    @State private var path: [Route] = []
    @State private var playing: Playlist?
    @State private var showSettings = false

    enum Browse: String, CaseIterable { case cards = "Cards", sets = "Sets", series = "Series" }
    enum Sort: String, CaseIterable { case recent = "Recent", worth = "Most valuable", name = "Name", set = "Set", series = "Series" }
    enum Route: Hashable { case set(String), series(String) }

    // MARK: Lists

    private var words: [String] { search.folded.split(separator: " ").map(String.init) }

    private var shown: [Entry] {
        let words = words
        let list = collection.entries.filter { e in
            guard !keepersOnly || collection.isKeeper(e) else { return false }
            guard !words.isEmpty else { return true }
            let text = [e.name, e.english, e.setName, e.series, e.rarity, e.language.label, e.number].joined(separator: " ").folded
            return words.allSatisfy { text.contains($0) }
        }
        switch sort {
        case .recent: return list.sorted { $0.added > $1.added }
        case .worth: return list.sorted { worth($0) > worth($1) }
        case .name: return list.sorted { collection.title($0).localizedStandardCompare(collection.title($1)) == .orderedAscending }
        case .set: return list.sorted { $0.setName != $1.setName ? $0.setName < $1.setName : Self.inOrder($0, $1) }
        case .series: return list.sorted { $0.series != $1.series ? $0.series < $1.series : $0.released != $1.released ? $0.released > $1.released : Self.inOrder($0, $1) }
        }
    }

    private func worth(_ e: Entry) -> Double { (collection.value(e) ?? 0) * Double(e.quantity) }
    private static func inOrder(_ a: Entry, _ b: Entry) -> Bool { a.number.localizedStandardCompare(b.number) == .orderedAscending }

    private func albums(_ list: [Entry], by browse: Browse) -> [Album] {
        let groups: [String: [Entry]] = Dictionary(grouping: list) { (e: Entry) -> String in browse == .sets ? e.setKey : e.series }
        var albums: [Album] = []
        for (key, entries) in groups {
            let ordered: [Entry] = entries.sorted { a, b in a.released != b.released ? a.released > b.released : Self.inOrder(a, b) }
            let newest: String = entries.map(\.released).max() ?? ""
            let setCount: Int = Set(entries.map(\.setKey)).count
            albums.append(Album(id: key, name: browse == .sets ? entries[0].setName : key, series: entries[0].series, date: newest, entries: ordered, sets: setCount))
        }
        return albums.sorted { a, b in a.date != b.date ? a.date > b.date : a.name < b.name }
    }

    private func cards(_ list: [Entry]) -> String { let n = list.reduce(0) { $0 + $1.quantity }; return "\(n) card\(n == 1 ? "" : "s")" }

    // MARK: Screen

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if collection.entries.isEmpty { empty } else { library }
            }
            .background(.black).toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .set(let key): page(collection.entries.filter { $0.setKey == key }, by: .sets)
                case .series(let name): page(collection.entries.filter { $0.series == name }, by: .series)
                }
            }
        }
        .fullScreenCover(item: $playing) { ViewerView(list: $0) }
        .sheet(isPresented: $showSettings) { SettingsView() }
        .onAppear {
            #if DEBUG
            if Demo.mode == "sets" { browse = .sets } else if Demo.mode != nil { browse = .cards }
            if Demo.mode == "card", let first = shown.first { playing = Playlist(title: "All cards", ids: shown.map(\.id), start: first.id) }
            #endif
        }
    }

    private var empty: some View {
        VStack(spacing: 10) {
            Spacer()
            HStack(spacing: -58) {
                ForEach(Array(["R", "W", "G"].enumerated()), id: \.offset) { i, type in
                    Standing(entry: Entry(blank: type), width: 124).rotation3DEffect(.degrees(Double(1 - i) * 58), axis: (x: 0, y: 1, z: 0), perspective: 0.5).zIndex(i == 1 ? 1 : 0)
                }
            }
            Text("Your collection starts here").font(.title2.bold())
            Text("Every card you scan lands in this tab.").foregroundStyle(Theme.soft)
            Button("Scan a card", action: startScanning).buttonStyle(ShineButton()).padding(.top, 8)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    private var library: some View {
        let list = shown, groups = browse == .cards || !words.isEmpty ? [] : albums(list, by: browse)
        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    ChromeTitle(text: "JAZKA")
                    Spacer()
                    Button { showSettings = true } label: { RoundIcon(name: "gearshape.fill") }.accessibilityLabel("Settings")
                }
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    ChromeTitle(text: collection.money(collection.total), size: 46)
                    Text(cards(collection.entries)).foregroundStyle(Theme.soft)
                }
                searchField
                if list.isEmpty {
                    Text(keepersOnly && words.isEmpty ? "Nothing worth \(collection.money(collection.keepPrice)) or more yet. You can change that amount in Settings." : "Nothing in your collection matches that.")
                        .foregroundStyle(Theme.soft).frame(maxWidth: .infinity).padding(.vertical, 30)
                } else {
                    CoverFlow(items: groups.isEmpty ? list.map { item($0) } : groups.map { item($0) }) { tapped in
                        if groups.isEmpty { play(list, tapped.id) } else { path.append(browse == .sets ? Route.set(tapped.id) : Route.series(tapped.id)) }
                    }
                    .padding(.horizontal, -16)
                }
                switcher
                filters
                if groups.isEmpty { grid(list) } else { shelves(groups) }
            }
            .padding(.horizontal, 16).padding(.bottom, 20)
        }
        .scrollDismissesKeyboard(.immediately)
        .refreshable { await collection.refreshPrices(force: true) }
    }

    private func item(_ e: Entry) -> FlowItem {
        FlowItem(id: e.id, entry: e, title: collection.title(e), subtitle: [e.setName, e.number].filter { !$0.isEmpty }.joined(separator: ", "), detail: (collection.isKeeper(e) ? "★ " : "") + (collection.value(e).map { collection.money($0) } ?? "No price"))
    }

    private func item(_ a: Album) -> FlowItem {
        FlowItem(id: a.id, entry: a.entries.max { worth($0) < worth($1) } ?? a.entries[0], title: a.name, subtitle: cards(a.entries), detail: collection.money(collection.total(a.entries)))
    }

    private func play(_ list: [Entry], _ start: String, title: String? = nil) {
        playing = Playlist(title: title ?? (!words.isEmpty ? "Search results" : keepersOnly ? "Worth keeping" : "All cards"), ids: list.map(\.id), start: start)
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundStyle(Theme.soft)
            TextField("Search your collection", text: $search, prompt: Text("Search your collection").foregroundStyle(Theme.soft)).autocorrectionDisabled().submitLabel(.done)
            if !search.isEmpty { Button { search = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.soft).frame(width: 32, height: 44) }.accessibilityLabel("Clear search") }
        }
        .padding(.horizontal, 14).frame(minHeight: 48).glossy(Theme.panel)
    }

    private var switcher: some View {
        HStack(spacing: 0) {
            ForEach(Browse.allCases, id: \.self) { b in
                Button { browse = b } label: {
                    Text(b.rawValue).font(.subheadline.weight(.semibold)).foregroundStyle(browse == b ? .white : Theme.soft).frame(maxWidth: .infinity, minHeight: 42)
                        .background { if browse == b { Color.clear.glossy(Theme.raised, radius: 11) } }.contentShape(.rect)
                }
                .buttonStyle(.plain).accessibilityAddTraits(browse == b ? .isSelected : [])
            }
        }
        .padding(3).background(LinearGradient(colors: [Color(hex: 0x08060B), Color(hex: 0x1A1523)], startPoint: .top, endPoint: .bottom), in: .rect(cornerRadius: 14)).overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.line) }
    }

    private var filters: some View {
        let keepers = collection.entries.filter { collection.isKeeper($0) }.count
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                if browse == .cards || !words.isEmpty {
                    Menu { Picker("Sort by", selection: $sort) { ForEach(Sort.allCases, id: \.self) { Text($0.rawValue) } } } label: { chip(Text("\(sort.rawValue) \(Image(systemName: "chevron.down"))"), on: false) }
                }
                Button { keepersOnly = false } label: { chip(Text("All"), on: !keepersOnly) }.accessibilityAddTraits(keepersOnly ? [] : .isSelected)
                Button { keepersOnly = true } label: { chip(Text("★ Worth keeping \(keepers)"), on: keepersOnly) }.accessibilityAddTraits(keepersOnly ? .isSelected : [])
            }
        }
    }

    @ViewBuilder private func chip(_ text: Text, on: Bool) -> some View {
        let label = text.font(.subheadline.weight(.semibold)).foregroundStyle(on ? Color.white : Theme.ink).padding(.horizontal, 15).frame(minHeight: 44)
        if on { label.glossy(Theme.shine, radius: 22) } else { label.overlay { Capsule().strokeBorder(Theme.line, lineWidth: 1) }.contentShape(.capsule) }
    }

    private func grid(_ list: [Entry]) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 148), spacing: 16, alignment: .top)], spacing: 22) {
            ForEach(list) { e in
                Button { play(list, e.id) } label: {
                    GridCell(entry: e, note: sort == .series ? e.series : nil)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func shelves(_ groups: [Album]) -> some View {
        LazyVStack(alignment: .leading, spacing: 20) {
            ForEach(groups) { a in
                VStack(alignment: .leading, spacing: 10) {
                    NavigationLink(value: browse == .sets ? Route.set(a.id) : Route.series(a.id)) { albumTitle(a) }.buttonStyle(.plain)
                    ScrollView(.horizontal, showsIndicators: false) {
                        LazyHStack(alignment: .top, spacing: 14) {
                            ForEach(a.entries.prefix(30)) { e in Button { play(a.entries, e.id, title: a.name) } label: { CoverCell(entry: e, width: 132, note: browse == .sets ? e.number : e.setName) }.buttonStyle(.plain) }
                        }
                        .padding(.horizontal, 16)
                    }
                    .padding(.horizontal, -16)
                }
            }
        }
    }

    private func albumTitle(_ a: Album) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 4) { Text(a.name).font(.title3.bold()); Image(systemName: "chevron.right").font(.footnote.bold()).foregroundStyle(Theme.soft) }
            Text([browse == .sets ? (a.series == a.name ? "" : a.series) : "\(a.sets) set\(a.sets == 1 ? "" : "s")", cards(a.entries), collection.money(collection.total(a.entries))].filter { !$0.isEmpty }.joined(separator: ", "))
                .font(.footnote.monospacedDigit()).foregroundStyle(Theme.soft)
        }
        .frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
    }

    // MARK: One set or series, laid out like an album

    @ViewBuilder private func page(_ entries: [Entry], by: Browse) -> some View {
        if let album = albums(entries, by: by).first, let best = album.entries.max(by: { worth($0) < worth($1) }) {
            let whole = by == .sets ? database.size(ofSet: best.setID, language: best.language) : 0, own = Set(album.entries.compactMap(\.cardID)).count
            ScrollView {
                VStack(spacing: 6) {
                    Standing(entry: best, width: 180).padding(.bottom, -44)
                    Text(album.name).font(.title.bold()).multilineTextAlignment(.center)
                    Text(by == .sets ? [album.series == album.name ? "" : album.series, String(album.date.prefix(4))].filter { !$0.isEmpty }.joined(separator: ", ") : "\(album.sets) set\(album.sets == 1 ? "" : "s")").foregroundStyle(Theme.soft)
                    Text("\(whole > 0 ? "\(own) of \(whole) cards" : cards(album.entries)), \(collection.money(collection.total(album.entries)))").font(.headline.monospacedDigit())
                    if whole > 0 {
                        Capsule().fill(Color(hex: 0x2A2438)).frame(width: 240, height: 5).overlay(alignment: .leading) { Capsule().fill(Theme.purple).frame(width: max(5, 240 * min(1, CGFloat(own) / CGFloat(whole)))) }.padding(.vertical, 6).accessibilityHidden(true)
                    }
                    Button { play(album.entries, album.entries[0].id, title: album.name) } label: { Label("Swipe through", systemImage: "rectangle.portrait.on.rectangle.portrait") }.buttonStyle(ShineButton()).padding(.vertical, 10)
                    LazyVStack(spacing: 0) {
                        ForEach(album.entries) { e in
                            Divider().overlay(Theme.line)
                            Button { play(album.entries, e.id, title: album.name) } label: { track(e) }.buttonStyle(.plain)
                        }
                    }
                }
                .padding(16).frame(maxWidth: .infinity)
            }
            .background { RadialGradient(colors: [Theme.purple.opacity(0.4), .clear], center: UnitPoint(x: 0.5, y: 0.18), startRadius: 0, endRadius: 320).background(.black).ignoresSafeArea() }
            .navigationBarTitleDisplayMode(.inline).toolbarBackground(.hidden, for: .navigationBar)
        } else {
            Color.black.onAppear { path.removeAll() }
        }
    }

    private func track(_ e: Entry) -> some View {
        HStack(spacing: 12) {
            Text(e.shortNumber).font(.footnote.monospacedDigit()).foregroundStyle(Theme.soft).frame(width: 36, alignment: .leading)
            Cover(entry: e, width: 40)
            VStack(alignment: .leading, spacing: 1) {
                Text(e.quantity > 1 ? "\(collection.title(e)) ×\(e.quantity)" : collection.title(e)).font(.body.weight(.semibold))
                Text([collection.secondName(e), e.rarity.isEmpty ? e.language.label : e.rarity].filter { !$0.isEmpty }.joined(separator: ", ")).font(.footnote).foregroundStyle(Theme.soft)
            }
            .lineLimit(1)
            Spacer(minLength: 4)
            if collection.isKeeper(e) { Image(systemName: "star.fill").font(.caption).foregroundStyle(Theme.lilac).accessibilityLabel("Worth keeping") }
            PriceText(entry: e, size: 17)
        }
        .padding(.vertical, 9).contentShape(.rect).accessibilityElement(children: .combine)
    }
}

/// A cover that fills its column.
private struct GridCell: View {
    let entry: Entry
    var note: String?
    @State private var width: CGFloat = 150

    var body: some View {
        CoverCell(entry: entry, width: width, note: note).frame(maxWidth: .infinity, alignment: .leading)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }
}

extension String {
    /// Lower case without accents, for searching.
    var folded: String { folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil) }
}
