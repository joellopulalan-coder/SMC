import SwiftUI

/// How hot the chip runs, in three steps. It colors the main card the way a cover colors a music popup.
enum Heat: Equatable {
    case cool, warm, hot

    /// The next step for a temperature. Going down needs 3 °C extra, so the color doesn't flicker around a limit.
    func next(at temperature: Double) -> Heat {
        let margin = 3.0
        switch self {
        case .cool: return temperature >= 80 ? .hot : temperature >= 60 ? .warm : .cool
        case .warm: return temperature >= 80 ? .hot : temperature < 60 - margin ? .cool : .warm
        case .hot: return temperature < 60 - margin ? .cool : temperature < 80 - margin ? .warm : .hot
        }
    }

    /// Both ends are dark enough for white text (at least 4.5:1), and none of them turns brown under glass.
    var tint: LinearGradient {
        let colors = switch self {
        case .cool: [Color(hex: 0x0A5BC4), Color(hex: 0x4A3BC8)]
        case .warm: [Color(hex: 0xC2410C), Color(hex: 0xB82A5C)]
        case .hot: [Color(hex: 0xC81E1E), Color(hex: 0x8E1246)]
        }
        return LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    /// The "cover" on the main card.
    var cover: [Color] {
        switch self {
        case .cool: [Color(hex: 0x5AC8FA), Color(hex: 0x2F7BF0), Color(hex: 0x6A3FD0)]
        case .warm: [Color(hex: 0xFFC24B), Color(hex: 0xFF7A2F), Color(hex: 0xD13C6A)]
        case .hot: [Color(hex: 0xFF9A3D), Color(hex: 0xF0412F), Color(hex: 0x8E1246)]
        }
    }

    var title: String {
        switch self {
        case .cool: tr("Running cool")
        case .warm: tr("Warming up")
        case .hot: tr("Running hot")
        }
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }

    // For text and figures: system orange and red are too light to read on a light background.
    // At least 4.5:1 on every card and tile.
    static let warmText = Color(light: 0xA83606, dark: 0xFF9230)
    static let hotText = Color(light: 0xBE1B1B, dark: 0xFF7B76)

    private init(light: UInt32, dark: UInt32) {
        self.init(nsColor: NSColor(name: nil) {
            NSColor(Color(hex: $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light))
        })
    }
}

/// Shared measurements. Things inside a card are concentric with it: outer radius minus the gap.
enum Look {
    static let radius: CGFloat = 24
    static let gap: CGFloat = 12
    static let motion = Animation.smooth(duration: 0.35)

    static func shape(_ radius: CGFloat = Look.radius) -> RoundedRectangle {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
    }
}

extension View {
    /// A flat card for content. Only the main card and the tab bar are glass, so the window stays light.
    func card(padding: CGFloat = 16, radius: CGFloat = Look.radius) -> some View {
        self.padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.primary.opacity(0.06), in: Look.shape(radius))
    }

    /// Liquid Glass from macOS 26, a material before that. The tint is a fill under the glass,
    /// because macOS drops `Glass.tint` in windows that aren't active.
    @ViewBuilder
    func glass<S: Shape>(_ tint: LinearGradient? = nil, in shape: S) -> some View {
        let tinted = background { if let tint { shape.fill(tint) } }
        #if compiler(>=6.2) && !RENDER
        if #available(macOS 26, *) {
            tinted.glassEffect(.regular, in: shape)
        } else {
            tinted.background(.regularMaterial, in: shape)
        }
        #else
        tinted.background(.regularMaterial, in: shape)
        #endif
    }
}

/// `@State` is a macro that the Command Line Tools can't expand, so hover lives in a small object.
final class Hover: ObservableObject {
    @Published var isOn = false
}

/// A capsule button. `prominent` fills it, for the one main action of a card.
struct PillButtonStyle: ButtonStyle {
    var tint: Color?
    var prominent = false

    func makeBody(configuration: Configuration) -> some View { Pill(style: self, configuration: configuration) }

    private struct Pill: View {
        let style: PillButtonStyle
        let configuration: Configuration
        @StateObject private var hover = Hover()
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .font(.callout.weight(.semibold))
                .lineLimit(1)
                .padding(.horizontal, 14)
                .frame(height: 32)
                .foregroundStyle(style.prominent ? Color.white : style.tint ?? .primary)
                .background(fill, in: .capsule)
                .contentShape(.capsule)
                .opacity(isEnabled ? 1 : 0.5)
                .onHover { hover.isOn = $0 }
                .animation(.smooth(duration: 0.15), value: hover.isOn)
        }

        private var fill: Color {
            if style.prominent { return (style.tint ?? Color(hex: 0x0A5BC4)).opacity(configuration.isPressed ? 0.75 : hover.isOn ? 0.9 : 1) }
            return .primary.opacity(configuration.isPressed ? 0.2 : hover.isOn ? 0.15 : 0.1)
        }
    }
}

/// A row of choices in one capsule. All parts have the same width, so nothing moves when the state changes.
struct PillPicker<Value: Hashable>: View {
    struct Option {
        let value: Value
        let title: String
        var symbol: String?
    }

    let label: String
    @Binding var selection: Value
    let options: [Option]
    var height: CGFloat = 28
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.value) { option in
                Button { withAnimation(Look.motion) { selection = option.value } } label: {
                    HStack(spacing: 6) {
                        if let symbol = option.symbol { Image(systemName: symbol) }
                        Text(option.title).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .font(.callout.weight(option.value == selection ? .semibold : .medium))
                    .foregroundStyle(option.value == selection ? .primary : .secondary)
                    .padding(.horizontal, 10)
                    .frame(maxWidth: .infinity)
                    .frame(height: height)
                    .background(.primary.opacity(option.value == selection ? 0.14 : 0), in: .capsule)
                    .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(option.value == selection ? .isSelected : [])
            }
        }
        .padding(3)
        .background(.primary.opacity(0.06), in: .capsule)
        .opacity(isEnabled ? 1 : 0.5)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }
}

/// A thin bar with a handle at the current value. The filled part can wave, higher as `wave` goes to 1.
/// It never moves by itself, not even between two readings: that would make macOS redraw the window
/// 120 times a second, also for the closed menu bar panel.
struct LevelBar: View {
    let fraction: Double
    var color: Color = .primary
    var wave: Double = 0
    var hasHandle = true

    var body: some View {
        let value = min(max(fraction, 0), 1)
        GeometryReader { geometry in
            let space: CGFloat = hasHandle ? 6 : 0
            // Without a handle, even a small share stays visible as a dot.
            let width = geometry.size.width
            let handle = hasHandle ? value * (width - 4) : value > 0 ? max(value * width, 5) : 0
            ZStack(alignment: .leading) {
                Capsule().fill(color.opacity(0.22))
                    .frame(width: max(0, width - handle - (hasHandle ? 4 + space : 0)), height: 4)
                    .offset(x: handle + (hasHandle ? 4 + space : 0))
                WaveLine(length: max(0, handle - space), height: 3.5 * wave)
                    .stroke(color, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                if hasHandle {
                    Capsule().fill(color).frame(width: 4, height: 18).offset(x: handle)
                }
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: hasHandle ? 20 : 6)
        .accessibilityHidden(true)
    }
}

private struct WaveLine: Shape {
    var length: CGFloat
    var height: Double

    func path(in rect: CGRect) -> Path {
        Path { path in
            // The round line ends stick out by half the line width.
            let start: CGFloat = 2, end = length - 2
            guard end > start else { return }
            for x in stride(from: start, through: end, by: 1.5) {
                // Flat at both ends, so it joins the handle neatly.
                let edge = min(x - start, end - x, 12) / 12
                let point = CGPoint(x: x, y: rect.midY + sin((x - start) / 24 * 2 * .pi) * height * edge)
                if x == start { path.move(to: point) } else { path.addLine(to: point) }
            }
        }
    }
}

/// A small "i" that explains a number when the pointer rests on it.
struct InfoMark: View {
    let text: String

    var body: some View {
        Image(systemName: "info.circle")
            .font(.caption)
            .foregroundStyle(.secondary)
            .help(text)
            .accessibilityLabel(text)
    }
}

struct Percent: View {
    let value: Double

    var body: some View {
        Text(verbatim: "\(Int((value * 100).rounded()))%").monospacedDigit()
    }
}
