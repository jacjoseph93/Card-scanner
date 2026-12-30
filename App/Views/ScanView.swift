import PhotosUI
import SwiftUI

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

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { space in
                let guide = Self.guide(in: space.size)
                ZStack {
                    background
                    GuideShape(box: guide).fill(.black.opacity(0.45), style: FillStyle(eoFill: true)).allowsHitTesting(false)
                    Corners().stroke(Theme.yellow, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round)).frame(width: guide.width, height: guide.height).position(x: guide.midX, y: guide.midY).allowsHitTesting(false)
                    VStack {
                        topBar
                        Spacer()
                        if state != .denied, state != .unavailable || model.isImporting || isDemo {
                            Text(model.hint).font(.headline).foregroundStyle(.white).padding(.horizontal, 14).padding(.vertical, 8).background(.black.opacity(0.6), in: .capsule)
                                .padding(.bottom, 12).accessibilityAddTraits(.updatesFrequently)
                        }
                    }
                }
                .onAppear { camera.setRegion(CardGuide.region(guide: guide, view: space.size)) }
                .onChange(of: space.size) { _, size in camera.setRegion(CardGuide.region(guide: Self.guide(in: size), view: size)) }
            }
            .background(.black).clipped()
            panel
        }
        .background(Theme.background)
        .task(id: isShowing && phase == .active) { await run() }
        .onChange(of: picked) { _, items in load(items) }
        .sheet(item: $searching) { purpose in
            SearchView(database: model.database, title: purpose == .fix ? "Which card is it?" : "Find a card") { card, language in
                switch purpose {
                case .fix: model.replaceCurrent(with: card)
                case .answer: model.answer(card)
                case .add: model.add(card, language: language)
                }
            }
        }
    }

    enum SearchPurpose: Int, Identifiable { case add, fix, answer; var id: Int { rawValue } }

    private var isDemo: Bool {
        #if DEBUG
        return Demo.mode != nil
        #else
        return false
        #endif
    }

    private func run() async {
        guard isShowing, phase == .active, !isDemo else { camera.stop(); torch = false; return }
        camera.onReading = { reading in MainActor.assumeIsolated { model.receive(reading) } }
        state = await camera.start(database: model.database)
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
        let top: CGFloat = 64, bottom: CGFloat = 60
        let height: CGFloat = max(80, min(size.height - top - bottom, size.width * 0.84 / CardGuide.ratio)), width = height * CardGuide.ratio
        return CGRect(x: (size.width - width) / 2, y: top + (size.height - top - bottom - height) / 2, width: width, height: height)
    }

    // MARK: Pieces

    @ViewBuilder private var background: some View {
        if isDemo {
            #if DEBUG
            Demo.Backdrop()
            #endif
        } else if state == .denied || state == .unavailable {
            VStack(spacing: 12) {
                Text(state == .denied ? "The camera is turned off for this app" : "No camera here").font(.title3.bold())
                Text(state == .denied ? "Allow it in Settings to scan live, or pick photos of your cards instead." : "Pick photos of your cards instead.").multilineTextAlignment(.center)
                if state == .denied, let url = URL(string: UIApplication.openSettingsURLString) { Link("Open Settings", destination: url).buttonStyle(.borderedProminent).tint(Theme.yellow).foregroundStyle(Theme.dark) }
            }
            .foregroundStyle(.white).padding(32)
        } else {
            CameraPreview(session: camera.session).accessibilityLabel("Camera")
        }
    }

    private var topBar: some View {
        HStack(spacing: 10) {
            Text("\(collection.count) card\(collection.count == 1 ? "" : "s"), \(collection.money(collection.total))").font(.subheadline.weight(.bold).monospacedDigit()).padding(.horizontal, 14).frame(minHeight: 44).background(.black.opacity(0.55), in: .capsule)
            Spacer()
            if camera.hasTorch || isDemo {
                round(torch ? "flashlight.on.fill" : "flashlight.off.fill", torch ? "Light off" : "Light on") { torch.toggle(); camera.setTorch(torch) }
            }
            PhotosPicker(selection: $picked, maxSelectionCount: 40, matching: .images) { icon("photo.on.rectangle") }.accessibilityLabel("Scan from photos")
            round("magnifyingglass", "Find a card by name") { searching = .add }
        }
        .foregroundStyle(.white).padding(.horizontal, 14).padding(.top, 8)
    }

    private func icon(_ name: String) -> some View { Image(systemName: name).font(.body.weight(.semibold)).frame(width: 44, height: 44).background(.black.opacity(0.55), in: .circle) }
    private func round(_ name: String, _ label: String, _ action: @escaping () -> Void) -> some View { Button(action: action) { icon(name) }.accessibilityLabel(label) }

    @ViewBuilder private var panel: some View {
        Group {
            if let question = model.question {
                QuestionPanel(question: question, database: model.database, pick: { model.answer($0) }, search: { searching = .answer }, keep: { model.saveUnlisted() }, skip: { model.close() })
            } else if let id = model.currentID, let entry = collection[id] {
                ResultPanel(entry: entry, isNew: model.isNew) { searching = .fix }
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Scan your raw cards").font(.title3.bold())
                    Text("English, Japanese and Chinese. Each card is named, priced and added to your list, and anything worth \(collection.money(collection.keepPrice)) or more gets flagged.").foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .foregroundStyle(Theme.ink).padding(16).background(Theme.panel, in: .rect(cornerRadius: 22)).padding(10)
    }
}

struct ResultPanel: View {
    let entry: Entry
    let isNew: Bool
    let fix: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                CardThumb(entry: entry, width: 56)
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.name).font(.title3.bold()).lineLimit(2).minimumScaleFactor(0.8)
                    if !entry.english.isEmpty { Text(entry.english).font(.subheadline.weight(.semibold)) }
                    Text([entry.setName, entry.number].filter { !$0.isEmpty }.joined(separator: " · ")).font(.footnote).foregroundStyle(Theme.soft).lineLimit(2)
                }
                Spacer(minLength: 0)
                PriceText(entry: entry)
            }
            .accessibilityElement(children: .combine)
            KeepBanner(entry: entry)
            PrintingPicker(entry: entry)
            HStack(spacing: 10) {
                QuantityStepper(entry: entry)
                Text(isNew ? "Added" : "Already had it").font(.footnote.weight(.semibold)).foregroundStyle(Theme.soft)
                Spacer(minLength: 0)
                Button("Wrong card", action: fix).buttonStyle(LineButton())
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
                Text(question.options.isEmpty ? "This card isn’t in the database" : "Which one is it?").font(.title3.bold())
                Spacer()
                Button("Skip", action: skip).font(.subheadline.weight(.semibold)).frame(minWidth: 44, minHeight: 44)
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
                .frame(maxHeight: 190).scrollBounceBehavior(.basedOnSize)
            }
            HStack(spacing: 10) {
                Button("Search", action: search).buttonStyle(LineButton())
                Button("Save as it is", action: keep).buttonStyle(LineButton())
            }
        }
    }
}

struct CardRow: View {
    let card: Card
    let language: Language
    let database: CardDatabase

    var body: some View {
        let set = database.set(of: card), shown: Language = set.asian ? (language == .english ? .japanese : language) : .english, name = card.name(shown)
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 1) {
                Text(set.asian && !card.en.isEmpty ? "\(name) (\(card.en))" : name).font(.body.weight(.semibold))
                Text([set.name(shown), String(set.date.prefix(4))].filter { !$0.isEmpty }.joined(separator: ", ")).font(.footnote).foregroundStyle(Theme.soft)
            }
            Spacer()
            Text(database.printedNumber(card)).font(.subheadline.monospacedDigit().weight(.semibold))
        }
        .multilineTextAlignment(.leading).contentShape(.rect).accessibilityElement(children: .combine)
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
