import CoreGraphics
import Foundation

/// One widget of a page: what it shows, on which cells, and which of its parts are switched on
/// (`FixedIslandLayout`). A page has at most one of a kind.
nonisolated struct IslandWidget: Sendable, Hashable, Identifiable {
    var kind: IslandWidgetKind
    var frame: GridRect
    /// The elements switched on.
    var options: Set<ElementID>

    var id: IslandWidgetKind { kind }

    /// Switched on, or always drawn (`ElementSpec.isRequired`).
    func shows(_ element: ElementID) -> Bool {
        options.contains(element) || kind.spec.required.contains(element)
    }

    /// How the widget draws `element`: its main button is a capsule only where there is room for one.
    func buttonLook(of element: ElementID) -> ButtonLook {
        let look = kind.spec.standardLooks[element] ?? .glass
        return look == .wideGlass && frame.width < 5 ? .glass : look
    }
}
