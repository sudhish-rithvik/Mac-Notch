import Foundation

/// What the app knows about one kind of widget, as data: its parts and the looks they have.
nonisolated struct WidgetKindSpec: Sendable {
    var title: String
    var symbol: String
    /// Its parts from the lowest to the topmost, where they overlap.
    var order: [ElementID]
    /// Always drawn: they have no switch.
    var required: Set<ElementID> = []
    /// How the widget draws its buttons, where that is not on Liquid Glass (`ButtonLook.glass`): a symbol that is no
    /// button alone, a main button wider.
    var standardLooks: [ElementID: ButtonLook] = [:]
}
