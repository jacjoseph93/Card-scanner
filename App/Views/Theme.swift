import SwiftUI

/// Black, purple and chrome.
enum Theme {
    static let ink = Color(hex: 0xF7F5FB), soft = Color(hex: 0xAEA8BB), line = Color.white.opacity(0.11)
    static let purple = Color(hex: 0x8B46FF), lilac = Color(hex: 0xC3A2FF), night = Color(hex: 0x0A080E)
    static let panel = gradient([(0x2A2338, 0), (0x17121F, 0.42), (0x0D0A13, 1)])
    static let raised = gradient([(0x453B5C, 0), (0x2C2540, 0.49), (0x211A31, 0.51), (0x292139, 1)])
    static let shine = gradient([(0xAB7BFF, 0), (0x8C49FF, 0.3), (0x7A36F2, 0.49), (0x6922E2, 0.51), (0x7A34EE, 1)])
    static let chrome = gradient([(0xFFFFFF, 0.12), (0xD9D0EA, 0.46), (0x9D90BA, 0.54), (0xF0EAFF, 0.88)])
    static let rim = LinearGradient(stops: [.init(color: .white.opacity(0.95), location: 0), .init(color: Color(hex: 0x8F82AD), location: 0.14), .init(color: Color(hex: 0x2B2438), location: 0.4),
                                            .init(color: Color(hex: 0x17131F), location: 0.62), .init(color: Color(hex: 0x9C8DBD), location: 0.88), .init(color: .white.opacity(0.8), location: 1)], startPoint: .topLeading, endPoint: .bottomTrailing)

    private static func gradient(_ stops: [(UInt32, CGFloat)]) -> LinearGradient {
        LinearGradient(stops: stops.map { Gradient.Stop(color: Color(hex: $0.0), location: $0.1) }, startPoint: .top, endPoint: .bottom)
    }

    /// Each energy type has a colour and a symbol, used for covers of cards without a photo.
    static func look(_ type: String) -> (color: Color, symbol: String) {
        switch type {
        case "G": (Color(hex: 0x5FBF45), "leaf.fill")
        case "R": (Color(hex: 0xFF7A33), "flame.fill")
        case "W": (Color(hex: 0x4FA9F0), "drop.fill")
        case "L": (Color(hex: 0xFFCB2E), "bolt.fill")
        case "P": (Color(hex: 0xB86FE0), "eye.fill")
        case "F": (Color(hex: 0xD18645), "mountain.2.fill")
        case "D": (Color(hex: 0x6C7C8E), "moon.fill")
        case "M": (Color(hex: 0xA9B8C4), "shield.fill")
        case "Y": (Color(hex: 0xF58BBB), "sparkles")
        case "N": (Color(hex: 0xC9A93C), "wind")
        case "C": (Color(hex: 0xCFC4A8), "star.fill")
        default: (Color(hex: 0x8B46FF), "rectangle.portrait.on.rectangle.portrait.fill")
        }
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
    }
}

extension View {
    /// A glossy surface: light along the top edge, dark along the bottom.
    func glossy<Fill: ShapeStyle>(_ fill: Fill, radius: CGFloat = 14) -> some View {
        background(fill, in: .rect(cornerRadius: radius)).overlay {
            RoundedRectangle(cornerRadius: radius)
                .strokeBorder(LinearGradient(colors: [.white.opacity(0.3), .white.opacity(0.08), .black.opacity(0.5)], startPoint: .top, endPoint: .bottom), lineWidth: 1)
                .allowsHitTesting(false)
        }
    }
}

struct ShineButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.headline).foregroundStyle(.white).shadow(color: .black.opacity(0.35), radius: 1, y: 1)
            .padding(.horizontal, 20).frame(minHeight: 50).glossy(Theme.shine).shadow(color: Theme.purple.opacity(0.4), radius: 12, y: 6)
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

struct RaisedButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink).padding(.horizontal, 14).frame(minHeight: 44)
            .glossy(Theme.raised).contentShape(.rect).opacity(configuration.isPressed ? 0.6 : 1)
    }
}

struct RoundIcon: View {
    let name: String
    var body: some View {
        Image(systemName: name).font(.body.weight(.semibold)).foregroundStyle(Theme.ink).frame(width: 44, height: 44).glossy(Theme.raised, radius: 22)
    }
}

struct ChromeTitle: View {
    let text: String
    var size: CGFloat = 32
    var body: some View { Text(text).font(.system(size: size, weight: .heavy)).tracking(-size * 0.03).foregroundStyle(Theme.chrome).lineLimit(1).minimumScaleFactor(0.5) }
}

/// A sunken track with one raised choice.
struct Switcher<Item: Hashable>: View {
    let items: [(Item, String)]
    @Binding var chosen: Item

    var body: some View {
        HStack(spacing: 0) {
            ForEach(items, id: \.0) { item, title in
                Button { chosen = item } label: {
                    Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(chosen == item ? .white : Theme.soft).frame(maxWidth: .infinity, minHeight: 42)
                        .background { if chosen == item { Color.clear.glossy(Theme.raised, radius: 11) } }.contentShape(.rect)
                }
                .buttonStyle(.plain).accessibilityAddTraits(chosen == item ? .isSelected : [])
            }
        }
        .padding(3).background(LinearGradient(colors: [Color(hex: 0x08060B), Color(hex: 0x1A1523)], startPoint: .top, endPoint: .bottom), in: .rect(cornerRadius: 14)).overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.line) }
    }
}

/// A track with a chrome knob, for skimming through a long row of cards.
struct Scrubber: View {
    let count: Int
    @Binding var index: Int

    var body: some View {
        GeometryReader { space in
            let span = max(1, space.size.width - 26)
            let x = count > 1 ? span * CGFloat(index) / CGFloat(count - 1) : 0
            ZStack(alignment: .leading) {
                Capsule().fill(Color(hex: 0x2A2438)).frame(height: 8)
                Capsule().fill(LinearGradient(colors: [Color(hex: 0xD9C2FF), Theme.purple], startPoint: .top, endPoint: .bottom)).frame(width: x + 13, height: 8)
                Circle().fill(RadialGradient(colors: [.white, Color(hex: 0xD5CBE6), Color(hex: 0x8D7FAB)], center: UnitPoint(x: 0.5, y: 0.2), startRadius: 2, endRadius: 22))
                    .frame(width: 26, height: 26).shadow(color: .black.opacity(0.7), radius: 4, y: 3).offset(x: x)
            }
            .frame(maxHeight: .infinity).contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                let part = (drag.location.x - 13) / span * CGFloat(count - 1)
                index = min(count - 1, max(0, Int(part.rounded())))
            })
        }
        .frame(height: 44)
        .accessibilityElement().accessibilityLabel("Position").accessibilityValue("\(index + 1) of \(count)")
        .accessibilityAdjustableAction { index = min(count - 1, max(0, index + ($0 == .increment ? 1 : -1))) }
    }
}
