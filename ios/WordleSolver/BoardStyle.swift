import SwiftUI

/// Native system colors carry the chrome; only the tiles bring their own.
enum Theme {
    static let tileBorder = dynamic(0xD3D6DA, 0x3A3A3C)
    static let tileBorderTyped = dynamic(0x878A8C, 0x565758)
    static let problem = Color(uiColor: .systemRed)

    static func dynamic(_ light: Int, _ dark: Int) -> Color {
        Color(uiColor: UIColor { traits in
            let rgb = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat(rgb >> 16) / 255,
                           green: CGFloat((rgb >> 8) & 255) / 255,
                           blue: CGFloat(rgb & 255) / 255, alpha: 1)
        })
    }
}

extension TileMark {
    var label: String {
        switch self {
        case .absent: "Absent"
        case .misplaced: "Misplaced"
        case .correct: "Correct"
        }
    }

    var colorName: String {
        switch self {
        case .absent: "Gray"
        case .misplaced: "Yellow"
        case .correct: "Green"
        }
    }

    var symbol: String {
        switch self {
        case .absent: "minus"
        case .misplaced: "arrow.left.arrow.right"
        case .correct: "checkmark"
        }
    }

    /// Wordle's feedback language, with the green deepened so white letters keep 3:1.
    var color: Color {
        switch self {
        case .absent: Theme.dynamic(0x787C7E, 0x3A3A3C)
        case .misplaced: Theme.dynamic(0xC9B458, 0xB59F3B)
        case .correct: Theme.dynamic(0x5A9A54, 0x538D4E)
        }
    }

    /// Yellow is too light for white letters, so it carries ink instead.
    var foreground: Color { self == .misplaced ? Color(white: 0.1) : .white }

    var next: TileMark { TileMark(rawValue: (rawValue + 1) % 3)! }
}

/// Shared press feedback: a quick dim plus a slight shrink, which Reduce Motion skips.
struct Pressable: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        PressedLabel(label: configuration.label, pressed: configuration.isPressed)
    }
}

private struct PressedLabel<Label: View>: View {
    let label: Label
    let pressed: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        label
            .contentShape(Rectangle())
            .opacity(pressed ? 0.7 : 1)
            .scaleEffect(pressed && !reduceMotion ? 0.97 : 1)
            .animation(.snappy(duration: pressed ? 0.1 : 0.22), value: pressed)
    }
}

/// The one filled action per screen: an ink capsule.
struct PrimaryAction: ButtonStyle {
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        PressedLabel(label: configuration.label
            .font(.headline)
            .foregroundStyle(enabled ? Color(uiColor: .systemBackground) : Color.secondary)
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(enabled ? Color.primary : Color(uiColor: .tertiarySystemFill), in: Capsule()),
                     pressed: configuration.isPressed)
            .animation(.smooth(duration: 0.2), value: enabled)
    }
}

/// Outlined capsule for everything one step below the primary action.
struct SecondaryAction: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        PressedLabel(label: configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.primary)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 44)
            .overlay { Capsule().strokeBorder(Color.primary.opacity(0.85), lineWidth: 1) },
                     pressed: configuration.isPressed)
    }
}

struct Tile: View {
    var letter: String
    var mark: TileMark?
    /// The open row's tile that the paint keys will color next.
    var selected = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityDifferentiateWithoutColor) private var withoutColor

    var body: some View {
        ZStack {
            Rectangle()
                .fill(mark?.color ?? .clear)
                .overlay {
                    if mark == nil || selected {
                        Rectangle().strokeBorder(border, lineWidth: selected ? 3 : 2)
                    }
                }
            // Letters scale with the tile so iPad's bigger board keeps phone proportions.
            GeometryReader { proxy in
                Text(letter)
                    .font(.system(size: proxy.size.width * 0.58, weight: .bold))
                    .minimumScaleFactor(0.3)
                    .lineLimit(1)
                    .foregroundStyle(mark?.foreground ?? .primary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            if let mark, withoutColor {
                Image(systemName: mark.symbol)
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(mark.foreground)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                    .padding(4)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .animation(.smooth(duration: 0.15), value: selected)
        // A quarter flip lands each color, like a tile turning over; Reduce Motion cross-fades instead.
        .keyframeAnimator(initialValue: 0.0, trigger: reduceMotion ? nil : mark) { content, angle in
            content.rotation3DEffect(.degrees(angle), axis: (x: 1, y: 0, z: 0), perspective: 0.4)
        } keyframes: { _ in
            CubicKeyframe(70, duration: 0.09)
            CubicKeyframe(0, duration: 0.16)
        }
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : nil, value: mark)
        .accessibilityHidden(true)
    }

    private var border: Color {
        if selected { return .primary }
        return letter.isEmpty ? Theme.tileBorder : Theme.tileBorderTyped
    }
}

/// Gray, yellow and green keys: the one way colors get painted, on the board and in the tree.
struct PaintKeys: View {
    var height: CGFloat = 54
    let paint: (TileMark) -> Void

    var body: some View {
        HStack(spacing: 8) {
            ForEach(TileMark.allCases, id: \.self) { mark in
                Button { paint(mark) } label: {
                    Text(mark.colorName)
                        .font(height < 50 ? .subheadline.weight(.semibold) : .headline)
                        .foregroundStyle(mark.foreground)
                        .frame(maxWidth: .infinity, minHeight: height)
                        .background(mark.color, in: RoundedRectangle(cornerRadius: 6))
                }
                .buttonStyle(Pressable())
                .accessibilityLabel("Paint \(mark.colorName.lowercased())")
            }
        }
    }
}

/// Five small squares showing one feedback pattern.
struct PatternChips: View {
    let marks: [TileMark]
    var side: CGFloat = 14

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Array(marks.enumerated()), id: \.offset) { _, mark in
                Rectangle().fill(mark.color).frame(width: side, height: side)
            }
        }
        .accessibilityHidden(true)
    }
}
