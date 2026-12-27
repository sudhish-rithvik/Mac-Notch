import SwiftUI

/// Draws a widget: each of its parts where `WidgetPlacement` puts it. Every kind of widget draws itself through this,
/// giving only what each part shows.
struct WidgetCanvas<Content: View>: View {
    let widget: IslandWidget
    let room: WidgetRoom
    @ViewBuilder let content: (PlacedPart) -> Content

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(WidgetPlacement.parts(of: widget, in: room)) { part in
                content(part)
                    .frame(width: max(part.frame.width, 0), height: max(part.frame.height, 0))
                    .offset(x: part.frame.minX, y: part.frame.minY)
            }
        }
        .frame(width: room.width, height: room.height, alignment: .topLeading)
    }
}
