import SwiftUI

/// One part of a widget where it is drawn: its slot with the look its kind gives it.
nonisolated struct PlacedPart: Equatable, Sendable, Identifiable {
    var id: ElementID
    var slot: WidgetSlot
    /// In the widget's inside: a text's box, a button's shape, any other part's edges.
    var frame: CGRect
    var look = ButtonLook.plain

    var text: TextSlot? { slot.text }
    var button: ButtonSlot? { slot.button }

    /// A button's own size, which its symbol goes by.
    var unit: CGFloat {
        let own = min(slot.frame.width, slot.frame.height)
        return look.hasShape ? slot.button?.shapeSide ?? own : own
    }
}

/// Puts a widget's parts in their places: the layout's slots, a button's shape as large as its look makes it, a picture
/// grown to the widget's edges.
nonisolated enum WidgetPlacement {
    /// Every part of `widget` in `room`, in the order they are drawn: lower ones first.
    static func parts(of widget: IslandWidget, in room: WidgetRoom) -> [PlacedPart] {
        let slots = WidgetLayouts.layout(widget, room).slots, order = widget.kind.spec.order
        return slots.enumerated().sorted {
            (order.firstIndex(of: $0.element.id) ?? -1, $0.offset) < (order.firstIndex(of: $1.element.id) ?? -1, $1.offset)
        }.map { place($0.element, of: widget, in: room) }
    }

    private static func place(_ slot: WidgetSlot, of widget: IslandWidget, in room: WidgetRoom) -> PlacedPart {
        var part = PlacedPart(id: slot.id, slot: slot, frame: slot.frame)
        switch slot.content {
        case .text: break
        case .button(let button):
            part.look = widget.buttonLook(of: slot.id)
            guard part.look.hasShape, !button.keepsFrame else { break }
            let frame = slot.frame, size = shapeSize(part.look, side: button.shapeSide ?? min(frame.width, frame.height), capsule: button.capsule)
            let origin = CGPoint(x: frame.minX + (frame.width - size.width) * button.anchor.x,
                                 y: frame.minY + (frame.height - size.height) * button.anchor.y)
            part.frame = inside(CGRect(origin: origin, size: size), room: room)
        case .drawing:
            if let edges = slot.edges { part.frame = edges }
        }
        return part
    }

    /// A button's shape: a circle as large as its room, or as tall and wider; as much larger or smaller
    /// as its look says.
    private static func shapeSize(_ look: ButtonLook, side: CGFloat, capsule ratio: CGFloat) -> CGSize {
        let height = side * look.size
        return CGSize(width: (look.isCapsule ? height * ratio : height).rounded(), height: height.rounded())
    }

    /// A capsule's width to its height.
    static let capsuleRatio: CGFloat = 1.5

    /// A text's box grows from where its text stands: one at a row's end to the left.
    static func boxFrame(_ size: CGSize, slot frame: CGRect, text: TextSlot) -> CGRect {
        let x: CGFloat = switch text.alignment {
        case .leading: frame.minX
        case .center: frame.midX - size.width / 2
        case .trailing: frame.maxX - size.width
        }
        let y: CGFloat = switch text.vertical {
        case .top: frame.minY
        case .center: frame.midY - size.height / 2
        case .bottom: frame.maxY - size.height
        }
        return CGRect(origin: CGPoint(x: x, y: y), size: size)
    }

    /// The least room between a button and its widget's edge.
    static let edgeInset: CGFloat = 3

    /// `frame` moved in from an edge of the widget it reaches past; in the middle where it is larger.
    private static func inside(_ frame: CGRect, room: WidgetRoom) -> CGRect {
        func axis(_ low: CGFloat, _ length: CGFloat, _ limit: CGFloat) -> CGFloat {
            let least = edgeInset - room.padding, most = limit + room.padding - edgeInset - length
            return least <= most ? min(max(low, least), most) : (limit - length) / 2
        }
        return CGRect(x: axis(frame.minX, frame.width, room.width), y: axis(frame.minY, frame.height, room.height),
                      width: frame.width, height: frame.height)
    }
}
