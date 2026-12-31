import SwiftUI

/// The face of a card: your own photo, or artwork drawn from its type when there is none.
struct Cover: View {
    let entry: Entry
    let width: CGFloat
    @Environment(CardCollection.self) private var collection

    var body: some View {
        let look = Theme.look(entry.type), height = width * 88 / 63
        ZStack {
            if let photo = collection.photo(entry.id) {
                Image(uiImage: photo).resizable().scaledToFill().frame(width: width, height: height)
            } else {
                Theme.night
                LinearGradient(stops: [.init(color: look.color.opacity(0.85), location: 0), .init(color: look.color.opacity(0.28), location: 0.6), .init(color: look.color.opacity(0.06), location: 1)], startPoint: .topLeading, endPoint: .bottomTrailing)
                Image(systemName: look.symbol).resizable().scaledToFit().frame(width: width * 0.78).foregroundStyle(.white.opacity(0.2)).offset(x: width * 0.2, y: height * 0.12)
                if entry.isShiny {
                    LinearGradient(colors: [.clear, .white.opacity(0.22), Color(hex: 0xD3B0FF).opacity(0.3), Color(hex: 0x8FE6FF).opacity(0.24), .clear, .white.opacity(0.14), .clear], startPoint: .topLeading, endPoint: .bottomTrailing)
                }
                if width >= 84 { words.frame(width: width, height: height) }
            }
            LinearGradient(stops: [.init(color: .white.opacity(0.28), location: 0), .init(color: .white.opacity(0.07), location: 0.3), .init(color: .clear, location: 0.305)], startPoint: .topLeading, endPoint: .bottomTrailing)
        }
        .frame(width: width, height: height).clipShape(.rect(cornerRadius: width * 0.05))
        .overlay { RoundedRectangle(cornerRadius: width * 0.05).strokeBorder(.white.opacity(0.2), lineWidth: 1) }
        .accessibilityHidden(true)
    }

    private var words: some View {
        VStack(alignment: .leading) {
            Text(entry.name).font(.system(size: width * 0.115, weight: .bold)).lineLimit(3)
            Spacer()
            HStack {
                Text(entry.shortNumber)
                Spacer()
                Text(entry.released.prefix(4))
            }
            .font(.system(size: width * 0.08, weight: .semibold)).opacity(0.85)
        }
        .foregroundStyle(.white).padding(width * 0.08)
    }
}

/// A cover standing on a black mirror.
struct Standing: View {
    let entry: Entry
    let width: CGFloat

    var body: some View {
        VStack(spacing: 3) {
            Cover(entry: entry, width: width)
            Cover(entry: entry, width: width).scaleEffect(x: 1, y: -1).frame(height: width * 38 / 63, alignment: .top).clipped()
                .overlay { LinearGradient(stops: [.init(color: .black.opacity(0.44), location: 0), .init(color: .black.opacity(0.84), location: 0.48), .init(color: .black, location: 0.84)], startPoint: .top, endPoint: .bottom) }
        }
    }
}

/// One stop in the flow: a card, or a set or series wearing its most valuable card.
struct FlowItem: Identifiable, Equatable {
    let id: String
    let entry: Entry
    let title: String, subtitle: String, detail: String
}

/// The old music player's Cover Flow. An invisible strip scrolls natively, one step per card, so flicks keep their momentum
/// and land on a card. Its position drives the covers: the middle one faces you and the rest stand at an angle.
struct CoverFlow: View {
    let items: [FlowItem]
    let open: (FlowItem) -> Void
    @State private var position = 0.0
    @State private var current: String?
    @State private var fan = 0.0
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(CardCollection.self) private var collection
    private let step: CGFloat = 72

    private var index: Int { min(max(0, Int(position.rounded())), max(0, items.count - 1)) }

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { space in
                let width = min(space.size.width * 0.46, 240), margin = max(0, (space.size.width - step) / 2)
                // The first layout pass can offer no width at all, and the sums below need some.
                if width > 20 { ZStack(alignment: .top) {
                    RadialGradient(colors: [Theme.purple.opacity(0.5), Theme.purple.opacity(0.16), .clear], center: UnitPoint(x: 0.5, y: 0.42), startRadius: 10, endRadius: space.size.width * 0.62)
                    FlowStage(items: items, position: position, fan: fan, width: width, room: space.size.width).padding(.top, 14)
                    strip(margin: margin, width: width, room: space.size.width)
                } }
            }
            .aspectRatio(1.07, contentMode: .fit)
            if items.indices.contains(index) { caption(items[index]).padding(.top, -18) }
            if items.count >= 8 { Scrubber(count: items.count, index: Binding(get: { index }, set: { jump(to: $0, animated: false) })).padding(.horizontal, 36) }
        }
        .sensoryFeedback(trigger: index) { _, _ in collection.buzz ? .selection : nil }
        .onAppear {
            if current == nil { current = items.first?.id }
            if still { fan = 1 } else { withAnimation(.easeOut(duration: 0.75)) { fan = 1 } }
        }
        .onChange(of: items.map(\.id)) { _, ids in if current.map({ !ids.contains($0) }) ?? true { current = ids.first; position = 0 } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Cover flow").accessibilityValue(items.indices.contains(index) ? "\(items[index].title), \(index + 1) of \(items.count)" : "")
        .accessibilityAdjustableAction { jump(to: index + ($0 == .increment ? 1 : -1)) }
        .accessibilityAction { if items.indices.contains(index) { open(items[index]) } }
    }

    private func strip(margin: CGFloat, width: CGFloat, room: CGFloat) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 0) { ForEach(items) { _ in Color.clear.frame(width: step) } }
                .scrollTargetLayout()
                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named("strip")).minX } action: { x in position = Double((margin - x) / step) }
        }
        .coordinateSpace(.named("strip"))
        .contentMargins(.horizontal, margin, for: .scrollContent)
        .scrollTargetBehavior(.viewAligned(limitBehavior: .never))
        .scrollPosition(id: $current, anchor: .center)
        .contentShape(.rect)
        .onTapGesture { point in
            // The front cover opens; one at the side comes forward.
            let x = point.x - room / 2, beyond = abs(x) - width * 0.48
            if beyond <= 0 { if items.indices.contains(index) { open(items[index]) } }
            else { jump(to: index + (x < 0 ? -1 : 1) * (1 + max(0, Int(((beyond - width * 0.41) / (width * 0.176)).rounded(.up))))) }
        }
    }

    private func jump(to i: Int, animated: Bool = true) {
        guard !items.isEmpty else { return }
        let id = items[min(max(0, i), items.count - 1)].id
        if animated, !still { withAnimation(.snappy) { current = id } } else { current = id }
    }

    private func caption(_ item: FlowItem) -> some View {
        VStack(spacing: 1) {
            Text(item.title).font(.title2.bold()).lineLimit(1)
            Text(item.subtitle).font(.subheadline).foregroundStyle(Theme.soft).lineLimit(1)
            Text(item.detail).font(.title3.bold().monospacedDigit()).foregroundStyle(Theme.lilac)
        }
        .padding(.horizontal, 20).frame(maxWidth: .infinity, minHeight: 84)
    }
}

private struct FlowStage: View {
    let items: [FlowItem]
    let position: Double, fan: Double
    let width: CGFloat, room: CGFloat

    var body: some View {
        let gap = width * 0.21, reach = Double(min(12, Int((room / 2 - width * 0.4) / (gap * 0.84)) + 2))
        let first = max(0, Int((position - reach).rounded(.down))), last = min(items.count - 1, Int((position + reach).rounded(.up)))
        ZStack {
            if first <= last {
                ForEach(Array(zip(first...last, items[first...last])), id: \.1.id) { i, item in
                    let away = Double(i) - position
                    let near = max(-1, min(1, away)), turn = abs(near)
                    Standing(entry: item.entry, width: width)
                        .overlay { Color.black.opacity(turn * 0.3 + min(0.45, max(0, abs(away) - 1) * 0.09)) }
                        .rotation3DEffect(.degrees(-near * 64), axis: (x: 0, y: 1, z: 0), perspective: 0.45)
                        .scaleEffect(1 - 0.147 * turn, anchor: UnitPoint(x: 0.5, y: 0.4))
                        .offset(x: (CGFloat(near) * width * 0.72 + CGFloat(away - near) * gap) * CGFloat(fan))
                        .zIndex(500 - abs(away) * 4)
                }
            }
        }
        .frame(maxWidth: .infinity).clipped().allowsHitTesting(false)
    }
}
