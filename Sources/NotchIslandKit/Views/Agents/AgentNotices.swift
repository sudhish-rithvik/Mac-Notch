import AppKit
import SwiftUI

/// Coding agents in the pill: an app's icon once, however many of its agents are about, and beside it a dot that stands still — grey
/// while they work, yellow while one waits for its user, green once one is done, until its user has been there. One icon has its dot in
/// the other ear; several stand on both sides.
struct AgentCompact: View {
    let places: Int
    let split: NotchSplit
    let height: CGFloat
    let glyphSide: CGFloat

    @Environment(AppModel.self) private var model

    var body: some View {
        NotchSplitBand(split: split, height: height) {
            AgentSide(isLeading: true, height: height, glyphSide: glyphSide)
        } trailing: {
            AgentSide(isLeading: false, height: height, glyphSide: glyphSide)
        }
        .frame(width: split.islandWidth, height: height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: AgentStyle.spoken(model.agents.marks)))
    }
}

/// What goes on beside the notch — the music, a timer, a call — as it is alone, and the agents outside it on both sides, as far from the
/// island's edges as its glyphs are without them.
struct AgentsOutside<Pill: View>: View {
    let activity: CompactActivity
    let pill: Pill

    @Environment(AppModel.self) private var model

    init(_ activity: CompactActivity, @ViewBuilder pill: () -> Pill) { (self.activity, self.pill) = (activity, pill()) }

    var body: some View {
        let layout = model.layout, places = layout.agentsBeside, height = layout.notch.height, presentation = IslandPresentation.compact(activity)
        pill
            .overlay(alignment: .top) {
                if places > 0 {
                    HStack(spacing: 0) {
                        AgentSide(isLeading: true, height: height, glyphSide: IslandLayout.agentGlyph(height))
                        Spacer(minLength: 0)
                        AgentSide(isLeading: false, height: height, glyphSide: IslandLayout.agentGlyph(height))
                    }
                    .padding(.horizontal, layout.shoulderRadius(for: presentation) + Metrics.Compact.inset)
                    .frame(width: layout.size(for: presentation).width, height: height)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: AgentStyle.spoken(model.agents.marks)))
                    .transition(.opacity)
                }
            }
    }
}

/// The agents on one side of the notch, in their own pill (`AgentCompact`) or outside another (`AgentsOutside`).
struct AgentSide: View {
    let isLeading: Bool
    let height: CGFloat
    /// The square one alone is centered in.
    let glyphSide: CGFloat

    @Environment(AppModel.self) private var model

    var body: some View {
        let standing = model.agents.standing
        AgentMarks(isLeading: isLeading, shown: standing.shown, rest: standing.rest, height: height, glyphSide: glyphSide)
    }
}

/// (Settings shows some, made up: `AgentsBesidePicture`.)
struct AgentMarks: View {
    let isLeading: Bool
    let shown: [AgentMark]
    let rest: Int
    let height: CGFloat
    let glyphSide: CGFloat

    var body: some View {
        if shown.count > 1 { several(shown, rest: rest) } else if let first = shown.first {
            Group {
                if isLeading { AgentIcon(brand: first.brand, side: IslandLayout.agentGlyph(height)) } else { AgentDot(state: first.state, side: IslandLayout.agentDot) }
            }
            .frame(width: glyphSide, height: glyphSide)
        }
    }

    private func several(_ marks: [AgentMark], rest: Int) -> some View {
        let pair = IslandLayout.agentPair(IslandLayout.agentGlyph(height)), all = marks.count + (rest > 0 ? 1 : 0), half = (all + 1) / 2
        return HStack(spacing: IslandLayout.agentGap) {
            ForEach(isLeading ? marks.prefix(half) : marks.dropFirst(half)) { mark in
                // The dot is on the notch's side of its icon, left and right alike.
                HStack(spacing: IslandLayout.agentDotGap) {
                    if !isLeading { AgentDot(state: mark.state, side: IslandLayout.agentDot) }
                    AgentIcon(brand: mark.brand, side: IslandLayout.agentGlyph(height))
                    if isLeading { AgentDot(state: mark.state, side: IslandLayout.agentDot) }
                }
                .transition(.opacity)
            }
            if !isLeading, rest > 0 {
                Text(verbatim: "+\(rest)")
                    .font(.system(size: 12, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(width: pair)
            }
        }
        // Both sides take the same room: with an odd one, the fewer stand in the middle of theirs.
        .frame(width: CGFloat(half) * pair + CGFloat(half - 1) * IslandLayout.agentGap)
    }
}

/// How an agent stands. It does not blink (asked for): it only changes its color.
struct AgentDot: View {
    let state: AgentSession.State
    let side: CGFloat

    var body: some View {
        Circle().fill(AgentStyle.color(state)).frame(width: side, height: side)
            .animation(.easeOut(duration: 0.25), value: state)
            .accessibilityHidden(true)
    }
}

/// An agent's own icon: its app's, where that is on this Mac, or else a sign in its color.
struct AgentIcon: View {
    let brand: AgentBrand
    let side: CGFloat

    @MainActor private static var known: [AgentBrand: NSImage] = [:]

    var body: some View {
        Group {
            if let image = Self.image(brand) {
                // (An app's icon has a margin of about a tenth round it.)
                Image(nsImage: image).resizable().interpolation(.high).frame(width: side * 1.16, height: side * 1.16)
            } else {
                Image(systemName: Self.symbol(brand))
                    .font(.system(size: side * 0.6, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: side, height: side)
                    .background(Self.color(brand), in: .rect(cornerRadius: side * 0.26, style: .continuous))
            }
        }
        .frame(width: side, height: side)
        .accessibilityHidden(true)
    }

    private static func image(_ brand: AgentBrand) -> NSImage? {
        if let image = known[brand] { return image }
        let icon: NSImage? = if case .app(let pid) = brand {
            NSRunningApplication(processIdentifier: pid)?.icon
        } else {
            brand.bundles.lazy.compactMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }.first.map { NSWorkspace.shared.icon(forFile: $0.path) }
        }
        guard let icon else { return nil }
        // As large as it is ever drawn, not every size the app has.
        let size = NSSize(width: 40, height: 40)
        icon.size = size
        guard let small = icon.cgImage(forProposedRect: nil, context: nil, hints: [.ctm: AffineTransform(scale: 2)]),
              let context = CGContext(data: nil, width: 80, height: 80, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return icon }
        context.interpolationQuality = .high
        context.draw(small, in: CGRect(x: 0, y: 0, width: 80, height: 80))
        let image = context.makeImage().map { NSImage(cgImage: $0, size: size) } ?? icon
        if known.count > 24 { known = [:] }
        known[brand] = image
        return image
    }

    private static func symbol(_ brand: AgentBrand) -> String {
        switch brand {
        case .claude: "asterisk"
        case .codex: "chevron.left.forwardslash.chevron.right"
        case .antigravity: "arrow.up"
        case .vibe: "waveform"
        case .cursor: "cursorarrow"
        case .opencode: "curlybraces"
        case .grok: "bolt.fill"
        case .t3: "t.square.fill"
        case .app: "app.fill"
        }
    }

    private static func color(_ brand: AgentBrand) -> Color {
        switch brand {
        case .claude: Color(red: 0.85, green: 0.47, blue: 0.34)
        case .codex: Color(red: 0.06, green: 0.64, blue: 0.5)
        case .antigravity: Color(red: 0.26, green: 0.52, blue: 0.96)
        case .vibe: Color(red: 0.98, green: 0.4, blue: 0.09)
        case .t3: Color(red: 0.62, green: 0.3, blue: 0.87)
        default: Color(white: 0.32)
        }
    }
}

/// An agent is done, was stopped by an error, or waits for the user where it runs: its icon and dot, the session by its name, how it
/// put it, and ↗ there.
struct AgentNoticeBanner: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let notice = model.agents.notice {
            let layout = model.layout, height = layout.notch.height
            let split = NotchSplit(layout: layout, presentation: .banner(.agentNotice), outerInset: Metrics.Compact.inset, clearance: Metrics.Compact.notchClearance)
            VStack(spacing: 0) {
                NotchSplitBand(split: split, height: height) {
                    HStack(spacing: 5) {
                        AgentIcon(brand: notice.session.brand, side: IslandLayout.agentGlyph(height))
                        AgentDot(state: Self.state(notice.kind), side: 8)
                    }
                    .padding(.leading, 6)
                } trailing: {
                    if let time = notice.seconds.flatMap(Self.time) {
                        Text(verbatim: time)
                            .font(.system(size: 12, weight: .semibold).monospacedDigit())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .padding(.trailing, 6)
                    }
                }
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 1) {
                        MarqueeTitle(text: Self.title(notice), fontSize: 15.5, color: .labelColor, hold: 1.2, isLeading: true)
                            .frame(height: 20)
                        Text(verbatim: Self.detail(notice))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if notice.host != nil || model.agents.isDemo {
                        Button {
                            model.agents.open(notice)
                        } label: {
                            Image(systemName: "arrow.up.forward")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: RecordingCard.rowHeight, height: RecordingCard.rowHeight)
                                .contentShape(.circle)
                                .glassEffect(Glass.regular.interactive(), in: .circle)
                        }
                        .buttonStyle(.plain)
                        .help(notice.host.map { String(localized: "Open \($0.name)") } ?? "")
                        .accessibilityLabel(Text("Open"))
                    }
                }
                .padding(.horizontal, split.contentInset + 6)
                .frame(maxHeight: .infinity)
            }
            .contentShape(.rect)
            .onTapGesture { model.agents.open(notice) }
        }
    }

    static func state(_ kind: AgentCenter.Notice.Kind) -> AgentSession.State {
        switch kind {
        case .done: .done
        case .failed: .failed
        case .needsUser: .asks
        }
    }

    /// The session's name; without one, the project's and how it stands.
    static func title(_ notice: AgentCenter.Notice) -> String {
        if let title = notice.session.title { return title }
        let project = notice.session.project
        return switch notice.kind {
        case .done: String(localized: "\(project) is done")
        case .failed: String(localized: "\(project) stopped")
        case .needsUser: String(localized: "\(project) needs you")
        }
    }

    /// What it said; where it is, when it said nothing.
    static func detail(_ notice: AgentCenter.Notice) -> String {
        // Of T3 Code's, whose model it was and where: its icon does not say it.
        let place = notice.session.place(withMachine: true)
        guard let text = notice.text.nonEmpty else { return "\(place) · \(AgentStyle.name(state(notice.kind)))" }
        return notice.session.mind == nil ? text : [notice.session.mind, notice.session.machine, text].compactMap { $0 }.joined(separator: " · ")
    }

    /// "4 min"; nothing for a turn over at once.
    static func time(_ seconds: TimeInterval) -> String? {
        guard seconds.isFinite, seconds >= 10 else { return nil }
        if seconds < 60 { return String(localized: "\(Int(seconds)) s") }
        let minutes = Int((seconds / 60).rounded())
        return minutes < 60 ? String(localized: "\(minutes) min") : String(localized: "\(minutes / 60) h \(minutes % 60) min")
    }
}
