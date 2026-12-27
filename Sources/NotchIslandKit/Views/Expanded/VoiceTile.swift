import SwiftUI

/// Voice to Text on Home's last quarter: a microphone to press, and Stop while it listens. The words are typed in the app in
/// front, not shown here; the last dictation can be copied, for one that went nowhere. Drawn at the design's size and zoomed as the widgets beside it are.
struct VoiceTile: View {
    let size: CGSize
    let corners: RectangleCornerRadii

    @Environment(AppModel.self) private var model
    @State private var copied = 0
    @State private var showsCopied = false

    /// Its place among the widgets, and their plate.
    static let widget = IslandWidget(kind: .upNext, frame: FixedIslandLayout.voice, options: [])

    var body: some View {
        let scale = WidgetZoom.scale(span: Self.widget.frame.size, size: size)
        let laid = WidgetZoom.laidSize(span: Self.widget.frame.size, size: size)
        content
            .padding(10)
            .frame(width: laid.width, height: laid.height)
            .scaleEffect(scale)
            .frame(width: max(size.width, 0), height: max(size.height, 0))
            .background { WidgetSurface(widget: Self.widget, size: size, accent: nil, corners: corners) }
            .whileShown {} stop: { model.voice.stop() }
    }

    private var content: some View {
        let voice = model.voice, canCopy = !voice.isActive && voice.phase != .finishing && !voice.transcript.isEmpty
        return VStack(spacing: 8) {
            Spacer(minLength: 0)
            HStack(spacing: 10) {
                microphone(44)
                if canCopy {
                    button(showsCopied ? "checkmark" : "doc.on.doc", 30, "Copy What You Said") {
                        voice.copy()
                        copied += 1
                    }
                }
            }
            .disabled(voice.phase == .finishing)
            Text(caption)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
        .task(id: copied) {
            guard copied > 0 else { return }
            showsCopied = true
            try? await Task.sleep(for: .seconds(1.2))
            showsCopied = false
        }
    }

    private var caption: String {
        switch model.voice.phase {
        case .idle where !model.voice.untyped.isEmpty: String(localized: "Not typed. Copy it instead")
        case .idle, .finishing: String(localized: "Voice to Text")
        case .preparing: String(localized: "Getting ready…")
        case .listening: model.voice.untyped.isEmpty ? String(localized: "Listening…") : String(localized: "Click where to type")
        case .failed(.noPermission): String(localized: "Allow the microphone")
        case .failed(.noAccessibility): String(localized: "Allow Accessibility, then press again")
        case .failed(.noMicrophone): String(localized: "No microphone")
        case .failed(.unavailable): String(localized: "Could not listen. Try again")
        }
    }

    private func microphone(_ side: CGFloat) -> some View {
        let isActive = model.voice.isActive
        return button(isActive ? "stop.fill" : "mic.fill", side, isActive ? "Stop" : "Voice to Text", tint: isActive ? .red : nil) { model.voice.toggle() }
    }

    private func button(_ symbol: String, _ side: CGFloat, _ title: LocalizedStringKey, tint: Color? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: side * 0.43, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: side, height: side)
                .background(tint ?? .white.opacity(0.16), in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(WidgetButtonPress())
        .help(title)
        .accessibilityLabel(Text(title))
    }
}
