import SwiftUI

enum Paper {
    static let background = color(0xF8F6EF, 0x191D20)
    static let surface = color(0xFFFDF8, 0x242A2D)
    static let ink = color(0x242C32, 0xF5F1E6)
    static let secondary = color(0x62665F, 0xBFBCB1)
    static let line = color(0xD6D5C9, 0x464D4D)
    static let accent = color(0xAB402C, 0xFFA48D)
    static let button = Color(red: 0.62, green: 0.22, blue: 0.15)
    static let night = Color(red: 0.13, green: 0.17, blue: 0.20)
    static let cream = Color(red: 0.98, green: 0.96, blue: 0.89)
    static let vermilion = Color(red: 1, green: 0.56, blue: 0.42)

    private static func color(_ light: Int, _ dark: Int) -> Color {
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

    var symbol: String {
        switch self {
        case .absent: "minus"
        case .misplaced: "arrow.left.arrow.right"
        case .correct: "checkmark"
        }
    }

    var color: Color {
        switch self {
        case .absent: Color(red: 0.34, green: 0.37, blue: 0.38)
        case .misplaced: Color(red: 0.96, green: 0.78, blue: 0.42)
        case .correct: Color(red: 0.18, green: 0.40, blue: 0.31)
        }
    }

    var foreground: Color { self == .misplaced ? Paper.night : .white }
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

struct PrimaryAction: ButtonStyle {
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        PressedLabel(label: configuration.label
            .font(.headline)
            .foregroundStyle(.white)
            .padding(.horizontal, 15)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(Paper.button, in: RoundedRectangle(cornerRadius: 6)),
                     pressed: configuration.isPressed)
            .opacity(enabled ? 1 : 0.45)
            .animation(.smooth(duration: 0.2), value: enabled)
    }
}

struct SecondaryAction: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        PressedLabel(label: configuration.label
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 13)
            .frame(minHeight: 48)
            .background(Paper.surface, in: RoundedRectangle(cornerRadius: 6))
            .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(Paper.ink.opacity(0.6)) },
                     pressed: configuration.isPressed)
    }
}

struct Tile: View {
    var letter: String
    var mark: TileMark?
    var active = false
    /// Staggers a row's color reveal from left to right.
    var revealDelay = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 3)
                .fill(mark?.color ?? (active ? Paper.surface : .clear))
                .overlay {
                    if mark == nil {
                        RoundedRectangle(cornerRadius: 3)
                            .strokeBorder(active ? Paper.accent : Paper.line, lineWidth: active ? 1.4 : 1)
                    }
                }
            if letter.isEmpty {
                if active {
                    Capsule().fill(Paper.accent.opacity(0.6)).frame(width: 9, height: 2)
                }
            } else {
                Text(letter)
                    .font(.system(.title2, design: .serif, weight: .bold))
                    .foregroundStyle(mark?.foreground ?? Paper.ink)
            }
            if let mark {
                Image(systemName: mark.symbol)
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(mark.foreground)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                    .padding(4)
                    .transition(.opacity)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .animation(.smooth(duration: 0.24).delay(reduceMotion ? 0 : revealDelay), value: mark)
        .animation(.smooth(duration: 0.18), value: active)
        // A small pop as the color lands; color still cross-fades with Reduce Motion on.
        .keyframeAnimator(initialValue: 1.0, trigger: reduceMotion ? nil : mark) { content, scale in
            content.scaleEffect(mark == nil ? 1 : scale)
        } keyframes: { _ in
            // A zero-length keyframe yields a NaN scale and hides the tile.
            LinearKeyframe(1.0, duration: max(revealDelay, 0.01))
            SpringKeyframe(1.07, duration: 0.12)
            SpringKeyframe(1.0, duration: 0.22)
        }
        .accessibilityHidden(true)
    }
}

/// The current guess's real feedback branches: one curve per branch, the largest highlighted.
/// Leaf size follows the share of answers in that branch.
struct StrategyDiagram: View {
    /// Answer counts per branch, largest first.
    var branches: [Int]
    static let shown = 5

    var body: some View {
        Canvas { context, size in
            let leaves = Array(branches.prefix(Self.shown))
            guard let largest = leaves.first, largest > 0 else { return }
            let root = CGPoint(x: 4, y: size.height / 2)
            for (i, count) in leaves.enumerated().reversed() {
                let y = leaves.count == 1 ? size.height / 2
                    : 4 + (size.height - 8) * CGFloat(i) / CGFloat(leaves.count - 1)
                let end = CGPoint(x: size.width - 6, y: y)
                let color = i == 0 ? Paper.vermilion : Paper.cream.opacity(0.35)
                // Each branch leaves the root level, then bends toward its leaf.
                var path = Path()
                path.move(to: root)
                path.addCurve(to: end, control1: CGPoint(x: size.width * 0.55, y: root.y),
                              control2: CGPoint(x: size.width * 0.45, y: y))
                context.stroke(path, with: .color(color), lineWidth: i == 0 ? 1.5 : 1)
                let side = 3 + 5 * (Double(count) / Double(largest)).squareRoot()
                context.fill(Path(CGRect(x: end.x - side / 2, y: y - side / 2, width: side, height: side)), with: .color(color))
            }
            context.fill(Path(CGRect(x: root.x - 3, y: root.y - 3, width: 6, height: 6)), with: .color(Paper.cream))
        }
        .accessibilityHidden(true)
    }
}
