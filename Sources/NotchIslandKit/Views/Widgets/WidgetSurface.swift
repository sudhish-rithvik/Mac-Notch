import SwiftUI

/// What a widget sits on: a faint plate in its corners, or on Liquid Glass a tile of Control Center's glass.
struct WidgetSurface: View {
    let corners: RectangleCornerRadii

    @Environment(\.widgetsOnCenterGlass) private var onCenterGlass

    var body: some View {
        if let radius = corners.uniformRadius {
            fill(RoundedRectangle(cornerRadius: radius, style: .continuous))
        } else {
            fill(UnevenRoundedRectangle(cornerRadii: corners, style: .continuous))
        }
    }

    @ViewBuilder private func fill<S: Shape>(_ shape: S) -> some View {
        if onCenterGlass {
            shape.fill(.black.opacity(IslandGlassStyle.tileDim)).glassEffect(IslandGlassStyle.controlCenterGlass, in: shape)
        } else {
            shape.fill(.white.opacity(0.112))
        }
    }
}
