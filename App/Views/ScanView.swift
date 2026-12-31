import PhotosUI
import SwiftUI
import UIKit

struct ScanView: View {
    @Bindable var model: ScanModel
    let isShowing: Bool
    @Environment(CardCollection.self) private var collection
    @Environment(\.scenePhase) private var phase
    @State private var camera = Camera()
    @State private var state = Camera.State.idle
    @State private var torch = false
    @State private var picked: [PhotosPickerItem] = []
    @State private var searching: SearchPurpose?
    @State private var playing: Playlist?
    @State private var showSettings = false

    enum SearchPurpose: Int, Identifiable { case add, fix, answer; var id: Int { rawValue } }

    var body: some View {
        VStack(spacing: 12) {
            header
            viewfinder
            panel
        }
        .padding(.horizontal, 14).padding(.bottom, 4)
        .task(id: running) { await run() }
        .onChange(of: collection.scanLanguages) { Task { await run() } }
        .onChange(of: picked) { _, items in load(items) }
        .onChange(of: currentKeeper) { _, id in if id != nil, collection.buzz { UIImpactFeedbackGenerator(style: .heavy).impactOccurred(intensity: 1) } }
        .sheet(isPresented: $showSettings) { SettingsView() }
        .fullScreenCover(item: $playing) { ViewerView(list: $0) }
        .sheet(item: $searching) { purpose in
            SearchView(database: model.database, title: purpose == .fix ? "Which card is it?" : "Look up a card") { card, language in
                switch purpose {
                case .fix: model.replaceCurrent(with: card)
                case .answer: model.answer(card)
                case .add: model.add(card, language: language)
                }
            }
        }
    }

    private var running: Bool { isShowing && phase == .active && playing == nil }
    /// The card on screen, once its price says it is worth keeping. Changing this gives the stronger buzz.
    private var currentKeeper: String? { model.currentID.flatMap { collection[$0] }.flatMap { collection.isKeeper($0) ? $0.id : nil } }

    private var isDemo: Bool {
        #if DEBUG
        return Demo.mode != nil
        #else
        return false
        #endif
    }

    private func run() async {
        guard running, !isDemo else { camera.stop(); torch = false; return }
        camera.onReading = { reading in MainActor.assumeIsolated { model.receive(reading) } }
        state = await camera.start(database: model.database, languages: collection.scanLanguages)
    }

    private func load(_ items: [PhotosPickerItem]) {
        guard !items.isEmpty else { return }
        picked = []
        Task {
            var images: [UIImage] = []
            for item in items { if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) { images.append(image) } }
            await model.importPhotos(images)
        }
    }

    static func guide(in size: CGSize) -> CGRect {
        let top: CGFloat = 22, bottom: CGFloat = 78
        let height: CGFloat = max(80, min(size.height - top - bottom, size.width * 0.82 / CardGuide.ratio)), width = height * CardGuide.ratio
        return CGRect(x: (size.width - width) / 2, y: top + (size.height - top - bottom - height) / 2, width: width, height: height)
    }

    // MARK: Pieces

    private var header: some View {
        HStack(spacing: 8) {
            ChromeTitle(text: "JAZKA")
            Spacer()
            Button { searching = .add } label: { RoundIcon(name: "magnifyingglass") }.accessibilityLabel("Look up a card")
            Button { showSettings = true } label: { RoundIcon(name: "gearshape.fill") }.accessibilityLabel("Settings")
        }
        .padding(.top, 4)
    }

    private var viewfinder: some View {
        GeometryReader { space in
            let guide = Self.guide(in: space.size)
            ZStack {
                background
                GuideShape(box: guide).fill(.black.opacity(0.5), style: FillStyle(eoFill: true)).allowsHitTesting(false)
                Corners().stroke(Theme.purple, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round)).shadow(color: Theme.purple, radius: 8)
                    .frame(width: guide.width, height: guide.height).position(x: guide.midX, y: guide.midY).allowsHitTesting(false)
                VStack {
                    Spacer()
                    controls
                }
            }
            .onAppear { camera.setRegion(CardGuide.region(guide: guide, view: space.size)) }
            .onChange(of: space.size) { _, size in camera.setRegion(CardGuide.region(guide: Self.guide(in: size), view: size)) }
        }
        .frame(minHeight: 240)
        .background(Theme.night).clipShape(.rect(cornerRadius: 30))
        .overlay {
            LinearGradient(stops: [.init(color: .white.opacity(0.13), location: 0), .init(color: .white.opacity(0.03), location: 0.24), .init(color: .clear, location: 0.245)], startPoint: .topLeading, endPoint: .bottomTrailing)
                .clipShape(.rect(cornerRadius: 30)).allowsHitTesting(false)
        }
        .overlay { RoundedRectangle(cornerRadius: 30).strokeBorder(Theme.rim, lineWidth: 2).allowsHitTesting(false) }
        .shadow(color: Theme.purple.opacity(0.28), radius: 24, y: 10)
    }

    private var controls: some View {
        HStack(spacing: 8) {
            Text(state == .denied || state == .unavailable ? (model.isImporting ? model.hint : "") : model.hint).font(.subheadline.weight(.semibold)).foregroundStyle(.white).lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.updatesFrequently)
            if camera.hasTorch || isDemo {
                Button { torch.toggle(); camera.setTorch(torch) } label: { RoundIcon(name: torch ? "flashlight.on.fill" : "flashlight.off.fill") }.accessibilityLabel(torch ? "Light off" : "Light on")
            }
            PhotosPicker(selection: $picked, maxSelectionCount: 40, matching: .images) { RoundIcon(name: "photo.on.rectangle") }.accessibilityLabel("Scan from photos")
        }
        .padding(.horizontal, 16).padding(.bottom, 14).padding(.top, 30)
        .background { LinearGradient(colors: [.clear, Theme.night.opacity(0.95)], startPoint: .top, endPoint: .bottom).allowsHitTesting(false) }
    }

    @ViewBuilder private var background: some View {
        if isDemo {
            #if DEBUG
            Demo.Backdrop()
            #endif
        } else if state == .denied || state == .unavailable {
            VStack(spacing: 12) {
                Text(state == .denied ? "The camera is turned off for Jazka" : "No camera here").font(.title3.bold())
                Text(state == .denied ? "Allow it in Settings to scan live, or pick photos of your cards instead." : "Pick photos of your cards instead.").multilineTextAlignment(.center).foregroundStyle(Theme.soft)
                if state == .denied, let url = URL(string: UIApplication.openSettingsURLString) { Link("Open Settings", destination: url).foregroundStyle(Theme.lilac).frame(minHeight: 44) }
            }
            .padding(40)
        } else {
            CameraPreview(session: camera.session).accessibilityLabel("Camera")
        }
    }

    private var panel: some View {
        Group {
            if let question = model.question {
                QuestionPanel(question: question, database: model.database, pick: { model.answer($0) }, search: { searching = .answer }, keep: { model.saveUnlisted() }, skip: { model.close() })
            } else if let id = model.currentID, let entry = collection[id] {
                ResultPanel(entry: entry, isNew: model.isNew, fix: { searching = .fix }, open: { playing = Playlist(title: "Just added", ids: recent, start: id) })
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Scan your raw cards").font(.title3.bold())
                    Text("English, Japanese or Chinese. Each card is named, priced and added to your collection, and anything worth \(collection.money(collection.keepPrice)) or more gets a star.")
                        .font(.subheadline).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(16).glossy(Theme.panel, radius: 26)
    }

    private var recent: [String] { collection.entries.sorted { $0.added > $1.added }.prefix(60).map(\.id) }
}

struct ResultPanel: View {
    let entry: Entry
    let isNew: Bool
    let fix: () -> Void
    let open: () -> Void
    @Environment(CardCollection.self) private var collection

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button(action: open) {
                HStack(alignment: .top, spacing: 14) {
                    Cover(entry: entry, width: 62)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(collection.title(entry)).font(.title3.bold()).lineLimit(2).minimumScaleFactor(0.8)
                        if !collection.secondName(entry).isEmpty { Text(collection.secondName(entry)).font(.subheadline.weight(.semibold)) }
                        Text([entry.setName, entry.number].filter { !$0.isEmpty }.joined(separator: ", ")).font(.footnote).foregroundStyle(Theme.soft).lineLimit(2)
                    }
                    Spacer(minLength: 0)
                    PriceText(entry: entry, size: 26)
                }
                .multilineTextAlignment(.leading).contentShape(.rect)
            }
            .buttonStyle(.plain).accessibilityElement(children: .combine)
            KeepBanner(entry: entry)
            PrintingPicker(entry: entry)
            HStack(spacing: 10) {
                QuantityStepper(entry: entry)
                Text(isNew ? "Added" : "Had it already").font(.footnote.weight(.semibold)).foregroundStyle(Theme.soft)
                Spacer(minLength: 0)
                Button("Wrong card", action: fix).buttonStyle(RaisedButton())
            }
        }
    }
}

struct QuestionPanel: View {
    let question: ScanModel.Question
    let database: CardDatabase
    let pick: (Card) -> Void
    let search: () -> Void
    let keep: () -> Void
    let skip: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(question.options.isEmpty ? "This card isn’t in the list" : "Which one is it?").font(.title3.bold())
                Spacer()
                Button("Skip", action: skip).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.lilac).frame(minWidth: 44, minHeight: 44)
            }
            if question.options.isEmpty {
                Text([question.read.rawName, question.read.printedNumber].filter { !$0.isEmpty }.joined(separator: ", ")).foregroundStyle(Theme.soft)
            } else {
                Text("Match the set and number at the bottom of your card.").font(.footnote).foregroundStyle(Theme.soft)
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(question.options, id: \.index) { card in
                            Button { pick(card) } label: { CardRow(card: card, language: question.language, database: database).padding(.vertical, 9) }.buttonStyle(.plain)
                            Divider().overlay(Theme.line)
                        }
                    }
                }
                .frame(maxHeight: 176).scrollBounceBehavior(.basedOnSize)
            }
            HStack(spacing: 10) {
                Button("Search", action: search).buttonStyle(RaisedButton())
                Button("None of these, keep it", action: keep).buttonStyle(RaisedButton())
            }
        }
    }
}

/// Everything except a card-shaped hole.
struct GuideShape: Shape {
    let box: CGRect
    func path(in rect: CGRect) -> Path { var p = Path(rect); p.addRoundedRect(in: box, cornerSize: CGSize(width: box.width * 0.05, height: box.width * 0.05)); return p }
}

struct Corners: Shape {
    func path(in r: CGRect) -> Path {
        let arm = r.width * 0.16, c = r.width * 0.05; var p = Path()
        let ends: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [(r.minX, r.minY, 1, 1), (r.maxX, r.minY, -1, 1), (r.maxX, r.maxY, -1, -1), (r.minX, r.maxY, 1, -1)]
        for (x, y, dx, dy) in ends {
            p.move(to: CGPoint(x: x, y: y + dy * arm)); p.addLine(to: CGPoint(x: x, y: y + dy * c))
            p.addQuadCurve(to: CGPoint(x: x + dx * c, y: y), control: CGPoint(x: x, y: y)); p.addLine(to: CGPoint(x: x + dx * arm, y: y))
        }
        return p
    }
}
