import SwiftUI
import UIKit

enum Theme {
    static let background = dynamic(0xFFD42E, 0x2C2407)
    static let panel = dynamic(0xFFFDF4, 0x40360F)
    static let ink = dynamic(0x1F1A08, 0xFFF5CF)
    static let soft = dynamic(0x6A5A1C, 0xD5C590)
    static let line = dynamic(0x1F1A08, 0xFFF5CF).opacity(0.16)
    static let button = dynamic(0x1F1A08, 0xFFD42E)
    static let buttonText = dynamic(0xFFF7D6, 0x2C2407)
    static let red = dynamic(0xC4201D, 0xFF8F7A)
    static let yellow = Color(hex: 0xFFD42E)
    static let dark = Color(hex: 0x1F1A08)

    private static func dynamic(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(Color(hex: dark)) : UIColor(Color(hex: light)) })
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
    }
}

struct MainButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.headline).foregroundStyle(Theme.buttonText).padding(.horizontal, 18).frame(maxWidth: .infinity, minHeight: 50)
            .background(Theme.button, in: .rect(cornerRadius: 14)).opacity(configuration.isPressed ? 0.75 : 1)
    }
}

struct LineButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink).padding(.horizontal, 14).frame(minHeight: 44)
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.ink.opacity(0.7), lineWidth: 1.5)).contentShape(.rect)
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

/// Your own photo of the card, or its number when there is none.
struct CardThumb: View {
    let entry: Entry
    var width: CGFloat = 52
    @Environment(CardCollection.self) private var collection

    var body: some View {
        Group {
            if let photo = collection.photo(entry.id) {
                Image(uiImage: photo).resizable().scaledToFill()
            } else {
                Theme.yellow.overlay(Text(entry.number.split(separator: "/").first.map(String.init) ?? "?").font(.caption.bold()).foregroundStyle(Theme.dark).minimumScaleFactor(0.6).padding(3))
                    .overlay(RoundedRectangle(cornerRadius: width * 0.08).strokeBorder(Theme.dark.opacity(0.35), lineWidth: 1.5))
            }
        }
        .frame(width: width, height: width * 88 / 63).clipShape(.rect(cornerRadius: width * 0.08)).accessibilityHidden(true)
    }
}

struct QuantityStepper: View {
    let entry: Entry
    @Environment(CardCollection.self) private var collection

    var body: some View {
        HStack(spacing: 0) {
            button("minus", "One fewer") { collection.setQuantity(entry.quantity - 1, for: entry.id) }
            Text("\(entry.quantity)").font(.headline.monospacedDigit()).frame(minWidth: 26).accessibilityLabel("\(entry.quantity) owned")
            button("plus", "One more") { collection.setQuantity(entry.quantity + 1, for: entry.id) }
        }
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.ink.opacity(0.7), lineWidth: 1.5))
    }

    private func button(_ symbol: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol).font(.body.weight(.semibold)).frame(width: 44, height: 44).contentShape(.rect) }
            .buttonStyle(.plain).accessibilityLabel(label)
    }
}

/// The price, or why there is none.
struct PriceText: View {
    let entry: Entry
    var font = Font.title2.bold()
    @Environment(CardCollection.self) private var collection

    var body: some View {
        if let value = collection.value(entry) {
            Text(collection.money(value)).font(font.monospacedDigit()).contentTransition(.numericText())
        } else if collection.priceStates[entry.id] == .looking {
            ProgressView().tint(Theme.ink).accessibilityLabel("Finding price")
        } else {
            Text(collection.priceStates[entry.id] == .offline ? "Offline" : "No price").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.soft)
        }
    }
}

/// Says in one line whether a card is worth keeping aside.
struct KeepBanner: View {
    let entry: Entry
    @Environment(CardCollection.self) private var collection

    var body: some View {
        if collection.isKeeper(entry) {
            banner(entry.looksBasic ? "Looks basic, but keep this one" : "Keep this one", "star.fill", strong: true)
        } else if let other = collection.hiddenKeeper(entry), let value = collection.value(other) {
            banner("Check the finish: \(other.label) sells for \(collection.money(value))", "eye.fill", strong: false)
        }
    }

    private func banner(_ text: String, _ symbol: String, strong: Bool) -> some View {
        Label(text, systemImage: symbol).font(.subheadline.weight(.bold)).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 12).padding(.vertical, 10)
            .foregroundStyle(strong ? Theme.buttonText : Theme.ink).background(strong ? Theme.button : Theme.yellow.opacity(0.35), in: .rect(cornerRadius: 12))
    }
}

/// Lets you say which version of the card you have.
struct PrintingPicker: View {
    let entry: Entry
    @Environment(CardCollection.self) private var collection

    var body: some View {
        if entry.printings.count > 1 {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Array(entry.printings.enumerated()), id: \.offset) { i, p in
                        let on = i == entry.chosen
                        Button { collection.choosePrinting(i, for: entry.id) } label: {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(p.label).font(.footnote.weight(on ? .bold : .medium))
                                Text(collection.money(collection.value(p) ?? 0)).font(.footnote.monospacedDigit())
                            }
                            .padding(.horizontal, 12).frame(minHeight: 44)
                            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(on ? Theme.ink : Theme.line, lineWidth: on ? 2.5 : 1.5)).contentShape(.rect)
                        }
                        .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                .padding(1)
            }
        }
    }
}
