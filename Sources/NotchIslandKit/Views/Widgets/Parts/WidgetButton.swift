import SwiftUI

/// A button of a widget, as its look sets it (`ButtonLook`): its symbol on a shape of Liquid Glass, or the symbol alone. It
/// is exactly its part's frame large, and the whole shape takes the click.
struct WidgetButton: View {
    let part: PlacedPart
    /// The system symbol it shows (`play.fill`…).
    let symbol: String
    /// Its name, for the pointer's help and VoiceOver, with an `action`.
    var title = ""
    var role = Role.plain
    /// The widget's colour; nil: the environment's tint.
    var tint: Color?
    /// Pressed; nil: it is drawn only (a readout's symbol).
    var action: (() -> Void)?

    enum Role {
        /// Any button: clear.
        case plain
        /// The one a widget is there for (Start, Pause): its glass in the widget's colour.
        case main
        /// No button at all, but the widget's symbol: quiet beside its text. Changed by a reading, it does not draw itself
        /// into the other: at rest nothing moves by itself.
        case symbol
    }

    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        if let action {
            Button(action: action) { button }
                .buttonStyle(WidgetButtonPress())
                .help(title)
                .accessibilityLabel(title)
        } else {
            button
        }
    }

    private var button: some View {
        let size = part.frame.size, shape = RoundedRectangle(cornerRadius: min(size.width, size.height) / 2, style: .continuous)
        return Image(systemName: symbol)
            .font(.system(size: Self.symbolPoints(symbol, in: part), weight: .semibold))
            .foregroundStyle(role == .symbol ? AnyShapeStyle(.secondary) : AnyShapeStyle(.primary))
            .contentTransition(role == .symbol ? .identity : .symbolEffect(.replace))
            .opacity(isEnabled ? 1 : 0.4)
            .frame(width: size.width, height: size.height)
            .background {
                if part.look.hasShape { Color.clear.glassEffect(Glass.clear.tint(glassTint).interactive(), in: shape) }
            }
            .contentShape(shape)
    }

    /// Enough to show the colour, little enough to stay clear.
    private var glassTint: Color? { role == .main ? (tint ?? .islandAccent).opacity(0.22) : nil }

    // MARK: The symbol

    /// The symbol's size as drawn in `part`.
    private static func symbolPoints(_ symbol: String, in part: PlacedPart) -> CGFloat {
        // On a shape small enough to sit inside it.
        let own = part.look.hasShape ? part.button?.shapedShare ?? 0.48 : part.button?.symbolShare ?? 0.62
        // Wide symbols (forward) no wider than the others are tall.
        let widest: CGFloat = part.look.hasShape ? max(0.6, own * 1.1) : 1.04
        return part.unit * min(own, widest / max(SymbolExtent.reach(symbol), 0.1))
    }

    /// Where its symbol's ink is, in its own frame's points: the system's sit off their frame's middle (play's to the right).
    static func symbolFrame(_ symbol: String, in part: PlacedPart) -> CGRect {
        let ink = SymbolInk.bounds(of: symbol), points = symbolPoints(symbol, in: part)
        return CGRect(x: ink.minX * points + part.frame.width / 2, y: ink.minY * points + part.frame.height / 2, width: ink.width * points, height: ink.height * points)
    }
}

/// How large the system draws a symbol, for its size: a symbol is sized by what it takes, not by its
/// font's points alone.
@MainActor enum SymbolExtent {
    private static var known: [String: CGFloat] = [:]

    /// Its longer side at one point of size.
    static func reach(_ symbol: String) -> CGFloat {
        if let reach = known[symbol] { return reach }
        let reference: CGFloat = 100
        let image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: reference, weight: .semibold))
        let reach = (image?.size).map { max($0.width, $0.height) / reference } ?? 1
        known[symbol] = reach
        return reach
    }
}

/// Pressed: a little smaller and dimmer, at once. (The glass answers the pointer by itself.)
struct WidgetButtonPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.75 : 1)
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
