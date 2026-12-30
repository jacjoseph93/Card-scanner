import SwiftUI

@main
struct CardScannerApp: App {
    @State private var scan: ScanModel?
    @State private var collection = CardScannerApp.makeCollection()

    var body: some Scene {
        WindowGroup {
            Group {
                if let scan { MainView(scan: scan) } else { LoadingView() }
            }
            .environment(collection)
            .tint(Theme.ink)
            .task {
                guard scan == nil else { return }
                let database = await Task.detached(priority: .userInitiated) { CardDatabase.bundled() }.value
                let model = ScanModel(database: database, collection: collection)
                #if DEBUG
                Demo.fill(model, collection)
                #endif
                scan = model
            }
        }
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
    @State private var tab = MainView.firstTab

    private static var firstTab: Int {
        #if DEBUG
        return Demo.mode == "list" || Demo.mode == "detail" ? 1 : 0
        #else
        return 0
        #endif
    }

    var body: some View {
        TabView(selection: $tab) {
            ScanView(model: scan, isShowing: tab == 0).tag(0).tabItem { Label("Scan", systemImage: "viewfinder") }
            CollectionView(database: scan.database, startScanning: { tab = 0 }).tag(1).tabItem { Label("My cards", systemImage: "rectangle.stack") }
        }
        .task { await collection.refreshPrices() }
        .onChange(of: phase) { _, now in
            if now == .background { collection.saveNow() }
        }
    }
}

struct LoadingView: View {
    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            ProgressView("Loading cards").tint(Theme.ink).foregroundStyle(Theme.ink)
        }
    }
}
