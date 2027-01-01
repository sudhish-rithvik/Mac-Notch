import SwiftUI

/// The Input page's left half: the MacBook's keyboard, off at one click.
struct KeyboardTile: View {
    let size: CGSize
    let corners: RectangleCornerRadii

    @Environment(AppModel.self) private var model

    var body: some View {
        let input = model.input
        InputTile(size: size, corners: corners, symbol: "keyboard", title: "Disable Keyboard",
                  caption: caption, isOff: input.isKeyboardOff) { input.setKeyboard(off: $0) }
    }

    private var caption: LocalizedStringKey {
        if model.input.keyboardFailed { return "Could not change the keyboard. Try again" }
        return model.input.isKeyboardOff ? "The keyboard is off until you switch it back or the Mac locks" : "Turns off the MacBook’s keyboard with one click"
    }
}

/// The right half: the MacBook's trackpad, off only after a yes. The page being shown is what it is watched by.
struct TrackpadTile: View {
    let size: CGSize
    let corners: RectangleCornerRadii

    @Environment(AppModel.self) private var model

    var body: some View {
        let input = model.input
        Group {
            if input.asksForTrackpad {
                InputTileFrame(size: size, corners: corners) { question }
            } else {
                InputTile(size: size, corners: corners, symbol: "rectangle.and.hand.point.up.left", title: "Disable Trackpad",
                          caption: caption, isOff: input.isTrackpadOff) { input.requestTrackpad(off: $0) }
            }
        }
        .whileShown { input.shown() } stop: { input.hidden() }
    }

    private var caption: LocalizedStringKey {
        let input = model.input
        if input.trackpadFailed { return "Could not change the trackpad. Try again" }
        guard input.isTrackpadOff else { return "Turns off the MacBook’s trackpad. Your mouse keeps working" }
        return input.hasMouse ? "The trackpad is off. Your mouse keeps working" : "No mouse connected. The trackpad goes off once there is one"
    }

    private var question: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Disable the trackpad?")
                .font(.system(size: 14, weight: .semibold))
            Text(model.input.hasMouse ? "Only your mouse will move the pointer. The trackpad comes back if the mouse disconnects."
                 : "No mouse is connected. The trackpad keeps working until you connect one.")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.secondary)
                .lineLimit(3)
                .minimumScaleFactor(0.85)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            HStack(spacing: 8) {
                button("Cancel", .white.opacity(0.16)) { model.input.cancelTrackpad() }
                button("Disable", .red) { model.input.confirmTrackpad() }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func button(_ title: LocalizedStringKey, _ fill: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 28)
                .background(fill, in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(WidgetButtonPress())
    }
}

/// A symbol and a switch, with what it does under them. The whole of it is drawn at the design's size and zoomed as the widgets are.
private struct InputTile: View {
    let size: CGSize
    let corners: RectangleCornerRadii
    let symbol: String
    let title: LocalizedStringKey
    let caption: LocalizedStringKey
    let isOff: Bool
    let set: (Bool) -> Void

    var body: some View {
        InputTileFrame(size: size, corners: corners) {
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Image(systemName: symbol)
                        .font(.system(size: 24, weight: .medium))
                        .foregroundStyle(isOff ? AnyShapeStyle(.red) : AnyShapeStyle(.primary))
                        .frame(height: 32)
                    Spacer(minLength: 8)
                    Toggle(title, isOn: Binding { isOff } set: { set($0) })
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.large)
                        .tint(.red)
                }
                Spacer(minLength: 0)
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                    .lineLimit(1)
                Text(caption)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(2, reservesSpace: true)
                    .minimumScaleFactor(0.85)
            }
        }
    }
}

private struct InputTileFrame<Content: View>: View {
    let size: CGSize
    let corners: RectangleCornerRadii
    @ViewBuilder let content: Content

    var body: some View {
        let laid = WidgetZoom.laidSize(span: FixedIslandLayout.keyboard.size, size: size)
        content
            .padding(14)
            .frame(width: laid.width, height: laid.height)
            .scaleEffect(WidgetZoom.scale(span: FixedIslandLayout.keyboard.size, size: size))
            .frame(width: max(size.width, 0), height: max(size.height, 0))
            .background { WidgetSurface(corners: corners) }
    }
}
