import SwiftUI

@main
struct JazkaApp: App {
    @State private var scan: ScanModel?
    @State private var trades: TradeBook?
    @State private var collection = JazkaApp.makeCollection()
    @State private var splashDone = false

    var body: some Scene {
        WindowGroup {
            ZStack {
                Color.black.ignoresSafeArea()
                if let scan, let trades { MainView(scan: scan).environment(trades) }
                if !splashDone || scan == nil { SplashView().transition(.opacity.combined(with: .scale(scale: 1.05))) }
            }
            .environment(collection)
            .foregroundStyle(Theme.ink)
            .tint(Theme.lilac)
            .preferredColorScheme(.dark)
            .task {
                guard scan == nil else { return }
                let opened = Date.now
                let database = await Task.detached(priority: .userInitiated) { CardDatabase.bundled() }.value
                let model = ScanModel(database: database, collection: collection)
                #if DEBUG
                Demo.fill(model, collection)
                #endif
                trades = JazkaApp.makeTrades(database, collection)
                scan = model
                try? await Task.sleep(for: .seconds(max(0.1, 1.7 - Date.now.timeIntervalSince(opened))))
                withAnimation(.easeIn(duration: 0.4)) { splashDone = true }
            }
        }
    }

    /// Trading runs in practice mode until there is an online service to join people up.
    private static func makeTrades(_ database: CardDatabase, _ collection: CardCollection) -> TradeBook {
        #if DEBUG
        if let demo = Demo.trades(database, collection) { return demo }
        #endif
        let samples = database.samples(["base1-2", "base1-15", "base1-10", "base1-58"])
        return TradeBook(backend: PracticeBackend(samples: samples, wanted: collection.entries.first.map { TradeCard($0) }))
    }

    private static func makeCollection() -> CardCollection {
        #if DEBUG
        if let demo = Demo.collection() { return demo }
        #endif
        return CardCollection()
    }
}

struct MainView: View {
    let scan: ScanModel
    @Environment(CardCollection.self) private var collection
    @Environment(\.scenePhase) private var phase
    @Environment(TradeBook.self) private var trades
    @State private var tab = MainView.firstTab
    @State private var trading: [TradeRoute] = []

    enum Tab { case scan, collection, trade }

    private static var firstTab: Tab {
        #if DEBUG
        if let mode = Demo.mode, ["list", "sets", "card"].contains(mode) { return .collection }
        if Demo.mode?.hasPrefix("trade") == true { return .trade }
        #endif
        return .scan
    }

    var body: some View {
        ZStack {
            ScanView(model: scan, isShowing: tab == .scan).opacity(tab == .scan ? 1 : 0).allowsHitTesting(tab == .scan).accessibilityHidden(tab != .scan)
            CollectionView(database: scan.database, isShowing: tab == .collection) { tab = .scan }.opacity(tab == .collection ? 1 : 0).allowsHitTesting(tab == .collection).accessibilityHidden(tab != .collection)
            TradeView(database: scan.database, path: $trading) { tab = .scan }.opacity(tab == .trade ? 1 : 0).allowsHitTesting(tab == .trade).accessibilityHidden(tab != .trade)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { if !typingPage { tabs } }
        .ignoresSafeArea(typingPage ? [] : .keyboard, edges: .bottom)
        .onChange(of: trades.starting) { _, id in
            if let id { trades.starting = nil; trading = [.new(id)]; tab = .trade }
        }
        #if DEBUG
        .onAppear { trading = Demo.path(trades) }
        #endif
        .task { await collection.refreshPrices() }
        .onChange(of: phase) { _, now in
            if now == .background { collection.saveNow() }
        }
    }

    /// Pages opened inside Trade have things to type, so the keyboard moves them up and the tab bar steps aside.
    private var typingPage: Bool { tab == .trade && !trading.isEmpty }

    private var tabs: some View {
        HStack(spacing: 0) {
            button(.scan, "Scan", "viewfinder")
            button(.collection, "Collection", "rectangle.portrait.on.rectangle.portrait.fill")
            button(.trade, "Trade", "arrow.left.arrow.right", badge: trades.needsYou)
        }
        .padding(5).background(.ultraThinMaterial, in: .capsule).glossy(LinearGradient(colors: [Color(hex: 0x4A4060).opacity(0.7), Color(hex: 0x120E1A).opacity(0.8)], startPoint: .top, endPoint: .bottom), radius: 33)
        .frame(maxWidth: 340).padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 4)
    }

    private func button(_ which: Tab, _ title: String, _ symbol: String, badge: Int = 0) -> some View {
        let on = tab == which
        return Button { tab = which } label: {
            VStack(spacing: 3) { Image(systemName: symbol).font(.body.weight(.semibold)).overlay(alignment: .topTrailing) { if badge > 0 { Text("\(badge)").font(.caption2.bold()).foregroundStyle(.white).padding(.horizontal, 5).frame(minWidth: 18, minHeight: 18).background(Theme.purple, in: .capsule).offset(x: 15, y: -7).accessibilityLabel("\(badge) new") } }; Text(title).font(.caption.weight(.semibold)) }
                .foregroundStyle(on ? Color.white : Theme.soft).frame(maxWidth: .infinity, minHeight: 52)
                .background { if on { Color.clear.glossy(Theme.shine, radius: 27).shadow(color: Theme.purple.opacity(0.45), radius: 8, y: 4) } }.contentShape(.capsule)
        }
        .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Two cards fan out, then a line of light reads the name.
struct SplashView: View {
    @State private var fanned = false
    @State private var read = false
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        ZStack {
            RadialGradient(colors: [Color(hex: 0x2B1257), .black], center: .center, startRadius: 0, endRadius: 420).ignoresSafeArea()
            VStack(spacing: 14) {
                ZStack {
                    card(Color(hex: 0x5A22C4)).rotationEffect(.degrees(fanned ? -13 : 0), anchor: .bottom)
                    card(Color(hex: 0x9A5CFF)).overlay { Hills().fill(Color(hex: 0xE9DCFF)).padding(8) }.rotationEffect(.degrees(fanned ? 9 : 0), anchor: .bottom)
                }
                .scaleEffect(fanned ? 1 : 0.86).padding(.bottom, 16)
                ChromeTitle(text: "JAZKA", size: 72).padding(.horizontal, 6)
                    .mask(alignment: .leading) { GeometryReader { g in Rectangle().frame(width: read ? g.size.width : 0) } }
                    .overlay { GeometryReader { g in Capsule().fill(Color(hex: 0xD9C2FF)).frame(width: 3).shadow(color: Theme.purple, radius: 12).offset(x: read ? g.size.width : 0).opacity(read ? 0 : 1) } }
                Text("Scanner").font(.title.weight(.medium)).foregroundStyle(Color(hex: 0xC9ADFF)).opacity(read ? 1 : 0).offset(y: read ? -10 : 0)
            }
        }
        .onAppear {
            if still { fanned = true; read = true; return }
            withAnimation(.spring(duration: 0.7)) { fanned = true }
            withAnimation(.easeInOut(duration: 0.75).delay(0.35)) { read = true }
        }
        .accessibilityElement(children: .ignore).accessibilityLabel("Jazka Scanner is opening")
    }

    private func card(_ color: Color) -> some View {
        RoundedRectangle(cornerRadius: 9).fill(color).frame(width: 66, height: 92).overlay { RoundedRectangle(cornerRadius: 9).strokeBorder(.white.opacity(0.35), lineWidth: 1) }
    }
}

struct Hills: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY + r.height * 0.52))
        p.addCurve(to: CGPoint(x: r.midX, y: r.minY + r.height * 0.5), control1: CGPoint(x: r.width * 0.18, y: r.height * 0.34), control2: CGPoint(x: r.width * 0.34, y: r.height * 0.38))
        p.addCurve(to: CGPoint(x: r.maxX, y: r.minY + r.height * 0.42), control1: CGPoint(x: r.width * 0.68, y: r.height * 0.66), control2: CGPoint(x: r.width * 0.82, y: r.height * 0.56))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY)); p.addLine(to: CGPoint(x: r.minX, y: r.maxY)); p.closeSubpath()
        p.addEllipse(in: CGRect(x: r.minX + r.width * 0.66, y: r.minY + r.height * 0.1, width: r.width * 0.2, height: r.width * 0.2))
        return p
    }
}
