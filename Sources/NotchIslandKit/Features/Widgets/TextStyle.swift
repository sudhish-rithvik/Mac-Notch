import Foundation

/// How a text of a widget is set (`TextSlot`).
nonisolated enum TextStyle {
    enum Design: Sendable { case standard, rounded }

    enum Alignment: Sendable { case leading, center, trailing }

    /// Where the text stands in its room, up and down.
    enum VerticalAlignment: Sendable { case top, center, bottom }
}
