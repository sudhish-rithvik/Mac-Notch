import Foundation

/// How a widget draws one of its buttons: its symbol on a shape of clear Liquid Glass, or, for a mere symbol, alone.
nonisolated struct ButtonLook: Sendable, Hashable {
    var hasShape = true
    /// Wider than tall; else a circle.
    var isCapsule = false
    /// The shape's size, as a share of its own (1: about as large as the symbol alone was).
    var size: Double = 1

    /// The symbol alone.
    static let plain = ButtonLook(hasShape: false)
    static let glass = ButtonLook()
    /// The main button of a widget with room for it: wider.
    static let wideGlass = ButtonLook(isCapsule: true)
    /// The buttons on both sides of a main one: lower and wider, on its middle.
    static let sideGlass = ButtonLook(isCapsule: true, size: 0.74)
}
