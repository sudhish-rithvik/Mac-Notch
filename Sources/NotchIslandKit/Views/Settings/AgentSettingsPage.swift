import SwiftUI

/// Settings ▸ AI Live Activities: one switch for all agents, then where they show, what they ask and that they are done (`AgentCenter`).
/// Each can be switched off on its tile, and there is no more to set for it: what is on this Mac is connected by the app itself. What needs its user is said, and only then.
struct AgentSettingsPage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Form {
            // What is looked for most comes first. With the first switch off the others are grey and folded.
            agents
            beside
            questions
            done
            rows
        }
        .onAppear { model.agents.connect() }
    }

    // MARK: Which

    private var agents: some View {
        let isOn = model.preferences.agents.isOn
        return Section {
            Toggle(isOn: Binding { isOn } set: { model.agents.turn($0) }) {
                InfoLabel("Show AI agents", "What your AI agents do comes to the notch, in the terminal, in their own apps and in editors. T3 Code also brings the ones on your other computers while it is open here. Chats that run in the cloud cannot be seen.")
            }
            AgentTiles()
            AgentTroubles()
        } header: {
            Text("Your AI Agents")
        } footer: {
            Text("Click an agent to switch it off or on. They connect by themselves, also one you install later: Mac-Notch adds its hooks to their settings and keeps a copy of each file. With Show AI agents off, the hooks are taken out again. Everything stays on this Mac.")
        }
        .settingsFeature(isOn: isOn)
    }

    // MARK: Where they show

    private var beside: some View {
        @Bindable var preferences = model.preferences
        let settings = preferences.agents, isOn = settings.isOn && settings.showsWorking
        return Section("Beside the Notch") {
            Toggle(isOn: $preferences.agents.showsWorking) {
                InfoLabel("Show agents beside the notch", "The icon of each agent at work, with a dot that says how it is. An agent in the app you are in has none, as you see it there, and none shows over a video in full screen. A question shows even with this off.")
            }
            .disabled(!settings.isOn)
            SettingPictureRow { AgentsBesidePicture(settings: settings) }
            AgentDotLegend()
                .settingsFolded(!isOn)
            Toggle(isOn: $preferences.agents.showsBusy) {
                InfoLabel("While they work", "Off, an agent comes only when it asks something, is done or was stopped by an error.")
            }
            .settingsFolded(!isOn)
            Toggle(isOn: $preferences.agents.besideMusic) {
                InfoLabel("Next to music, timers and calls", "The agents stand outside what is there already. Off, they wait until it is gone, unless one asks you something.")
            }
            .settingsFolded(!isOn)
            Toggle(isOn: $preferences.agents.showsSeveral) {
                InfoLabel("Several side by side", "Up to four apps. Off, only the one that needs you most.")
            }
            .settingsFolded(!isOn)
        }
        .settingsFeature(isOn: isOn)
    }

    private var rows: some View {
        @Bindable var preferences = model.preferences
        let settings = preferences.agents, isOn = settings.isOn && settings.showsRows
        return Section("In the Open Notch") {
            Toggle(isOn: $preferences.agents.showsRows) {
                InfoLabel("List what each one is doing", "A row for every chat under your widgets, up to four: its name, the agent and how long it has been at it. The button at its end takes you there.")
            }
            .disabled(!settings.isOn)
            SettingPictureRow { AgentRowsPicture(settings: settings) }
            Toggle(isOn: $preferences.agents.showsSaid) {
                InfoLabel("What it said last", "The beginning of its last message.")
            }
            .settingsFolded(!isOn)
            Toggle(isOn: $preferences.agents.showsMachine) {
                InfoLabel("Which computer it is on", "For agents in T3 Code, which can also run on your other computers.")
            }
            .settingsFolded(!isOn)
        }
        .settingsFeature(isOn: isOn)
    }

    // MARK: What they ask, and that they are done

    private var questions: some View {
        @Bindable var preferences = model.preferences
        let settings = preferences.agents, isOn = settings.isOn && settings.asksHere
        return Section {
            Toggle(isOn: $preferences.agents.asksHere) {
                InfoLabel("Answer in the notch", "What an agent asks for is shown whole, with Allow and Deny. One that can only be answered in its own app has a button that takes you there. Off, you see a yellow dot and answer where it runs.")
            }
            .disabled(!settings.isOn)
            SettingPictureRow { ActivityPicture(activity: .agent, size: IslandPhoto.agentsSize) { AgentPicture() } }
            NoticeDuration(title: "Shown for", value: $preferences.agents.duration, range: AgentSettings.durations, step: 1)
                .settingsFolded(!isOn)
        } header: {
            Text("Questions")
        } footer: {
            Text("Nothing is allowed without your click.")
        }
        .settingsFeature(isOn: isOn)
    }

    private var done: some View {
        @Bindable var preferences = model.preferences
        let settings = preferences.agents
        return Section("When One Is Done") {
            Toggle(isOn: $preferences.agents.saysDone) {
                InfoLabel("Say when an agent is done", "A notice with its name and the beginning of what it said, also when an error stopped it, and over a video in full screen. Not while you are looking at it.")
            }
            .disabled(!settings.isOn)
            SettingPictureRow { ActivityPicture(activity: .agentDone) { EmptyView() } }
        }
        .settingsFeature(isOn: settings.isOn && settings.saysDone)
    }
}

/// The agents there are, each with whether NotchIsland hears it on this Mac. A click switches one off or on by itself; those that are on
/// have the ring of a picked picture (`PictureChoice`).
private struct AgentTiles: View {
    @Environment(AppModel.self) private var model

    enum Tone { case on, waits, off }

    var body: some View {
        HStack(alignment: .top, spacing: SettingsForm.inset) {
            ForEach(AgentMaker.allCases, id: \.self) { maker in
                tile(AgentBrand(maker), maker == .codex ? String(localized: "Codex, ChatGPT") : maker.name, state(maker), canSwitch: canSwitch(maker)) {
                    if model.preferences.agents.quiet.remove(maker) == nil { model.preferences.agents.quiet.insert(maker) }
                }
            }
            tile(.t3, AgentBrand.t3.name, t3, canSwitch: settings.isOn && !settings.t3TakenOut && T3Local.isInstalled) {
                model.preferences.agents.t3Quiet.toggle()
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var settings: AgentSettings { model.preferences.agents }

    /// It is on this Mac, and there is no more to it than being switched.
    private func canSwitch(_ maker: AgentMaker) -> Bool {
        settings[maker] && (settings.hooked.contains(maker) || model.agents.problems[maker] ?? .notFound != .notFound)
    }

    private func state(_ maker: AgentMaker) -> (Tone, String) {
        let settings = model.preferences.agents
        if !settings.isOn { return (.off, String(localized: "Off")) }
        if !settings[maker] { return (.waits, String(localized: "Removed")) }
        if canSwitch(maker), settings.quiet.contains(maker) { return (.off, String(localized: "Off")) }
        guard settings.hooked.contains(maker) else {
            let isMissing = model.agents.problems[maker] ?? .notFound == .notFound
            return isMissing ? (.off, String(localized: "Not installed")) : (.waits, String(localized: "Not connected"))
        }
        return maker == .codex && !settings.codexHeard ? (.waits, String(localized: "Waits for you")) : (.on, String(localized: "Connected"))
    }

    private var t3: (Tone, String) {
        let settings = model.preferences.agents, links = model.agents.t3
        if !settings.isOn { return (.off, String(localized: "Off")) }
        if settings.t3TakenOut { return (.waits, String(localized: "Removed")) }
        guard T3Local.isInstalled else { return (.off, String(localized: "Not installed")) }
        if settings.t3Quiet { return (.off, String(localized: "Off")) }
        guard let link = settings.t3.first else { return links.isPairing ? (.off, String(localized: "Connecting…")) : (.off, String(localized: "Once it is open")) }
        return switch links.states[link.id] {
        case .on: (.on, String(localized: "Connected"))
        case .connecting, nil: (.off, String(localized: "Connecting…"))
        case .offline: (.off, String(localized: "Once it is open"))
        case .refused, .unknownVersion: (.waits, String(localized: "Not connected"))
        }
    }

    private func tile(_ brand: AgentBrand, _ name: String, _ state: (tone: Tone, text: String), canSwitch: Bool, flip: @escaping () -> Void) -> some View {
        let isOn = canSwitch && !settings.isQuiet(brand)
        return Button(action: flip) { face(brand, name, state, isOn: isOn) }
            .buttonStyle(.plain)
            // (Not disabled: that would dim what is grey already.)
            .allowsHitTesting(canSwitch)
            .animation(.easeOut(duration: 0.2), value: isOn)
            .accessibilityAddTraits(isOn ? [.isToggle, .isSelected] : .isToggle)
    }

    private func face(_ brand: AgentBrand, _ name: String, _ state: (tone: Tone, text: String), isOn: Bool) -> some View {
        VStack(spacing: 7) {
            AgentIcon(brand: brand, side: 34)
                .saturation(state.tone == .off ? 0 : 1)
                .opacity(state.tone == .off ? 0.45 : 1)
            VStack(spacing: 3) {
                Text(verbatim: name)
                    .font(.callout.weight(.medium))
                    .foregroundStyle(state.tone == .off ? AnyShapeStyle(SettingsPalette.secondary) : AnyShapeStyle(.primary))
                HStack(spacing: 4) {
                    switch state.tone {
                    case .on: Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                    case .waits: Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.orange)
                    case .off: EmptyView()
                    }
                    Text(verbatim: state.text).foregroundStyle(SettingsPalette.secondary)
                }
                .font(.caption)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.75)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .background(.white.opacity(0.05), in: .rect(cornerRadius: SettingsForm.pictureRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: SettingsForm.pictureRadius, style: .continuous)
                .strokeBorder(isOn ? Color.islandAccent : .white.opacity(0.12), lineWidth: isOn ? 3 : 1)
        }
        .contentShape(.rect(cornerRadius: SettingsForm.pictureRadius, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// What only the user can put right, a row each; nothing while all is well.
private struct AgentTroubles: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let agents = model.agents, settings = model.preferences.agents
        if settings.isOn {
            if settings.hooked.contains(.claude), ClaudeSettingsFile.user(.claude).disablesHooks {
                StatusLabel(title: String(localized: "All hooks are switched off in Claude Code's settings"), tone: .attention)
            }
            if settings[.codex], !settings.quiet.contains(.codex), settings.hooked.contains(.codex), !settings.codexHeard {
                LabeledContent {
                    Text("Type /hooks in Codex, or open Settings ▸ Hooks in ChatGPT, and trust Mac-Notch's")
                        .font(.caption)
                        .foregroundStyle(SettingsPalette.secondary)
                        .multilineTextAlignment(.trailing)
                } label: {
                    StatusLabel(title: String(localized: "Codex has to let Mac-Notch in once"), tone: .attention)
                }
            }
            ForEach(AgentMaker.allCases.filter(settings.takenOut.contains), id: \.self) { maker in
                removed(maker.name) { agents.putBack(maker) }
            }
            if settings.t3TakenOut { removed(AgentBrand.t3.name) { agents.putBackT3() } }
        }
        ForEach(AgentMaker.allCases.filter { agents.problems[$0] ?? .notFound != .notFound }, id: \.self) { maker in
            if let problem = agents.problems[maker] { row(problem, maker) }
        }
        if settings.isOn {
            if !settings.t3Quiet, let problem = agents.t3.problem { StatusLabel(title: problem, tone: .attention) }
            if settings.hasHooks, !agents.isListening {
                StatusLabel(title: String(localized: "Agents cannot reach Mac-Notch. Restart Mac-Notch"), tone: .attention)
            }
        }
    }

    private func removed(_ name: String, _ connect: @escaping () -> Void) -> some View {
        LabeledContent {
            Button("Connect Again", action: connect)
        } label: {
            StatusLabel(title: String(localized: "Mac-Notch was removed in \(name)"), tone: .attention)
        }
    }

    private func row(_ problem: ClaudeSettingsFile.Failure, _ maker: AgentMaker) -> some View {
        LabeledContent {
            if problem == .unreadable { Button("Show File") { NSWorkspace.shared.activateFileViewerSelecting([ClaudeSettingsFile.user(maker).url]) } }
        } label: {
            StatusLabel(title: Self.text(problem, maker), tone: .attention)
        }
    }

    private static func text(_ problem: ClaudeSettingsFile.Failure, _ maker: AgentMaker) -> String {
        switch problem {
        case .notFound: ""
        case .unreadable: String(localized: "\(maker.name)'s settings could not be read, so nothing was changed")
        case .appNotInstalled: String(localized: "Move Mac-Notch to Applications to connect \(maker.name)")
        case .notWritten(let why): String(localized: "\(maker.name)'s settings could not be saved: \(why)")
        }
    }
}

/// The question in miniature, where there is no photograph of it (tests, a bare `swift run`).
struct AgentPicture: View {
    @Environment(\.settingsPictureScale) private var k

    var body: some View {
        MiniDesktop(width: 150, height: 66) {
            MiniIsland(width: 104, height: MiniMetrics.menuBar + 32) {
                VStack(alignment: .leading, spacing: 3 * k) {
                    Text(verbatim: "npm run build")
                        .font(.system(size: 5.5 * k, design: .monospaced))
                        .padding(3 * k)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(.white.opacity(0.1), in: .rect(cornerRadius: 3 * k))
                    HStack(spacing: 3 * k) {
                        Spacer(minLength: 0)
                        Text("Deny").padding(.horizontal, 5 * k).padding(.vertical, 2 * k).background(.white.opacity(0.2), in: .capsule)
                        Text("Allow").padding(.horizontal, 5 * k).padding(.vertical, 2 * k).background(UpdateStyle.green, in: .capsule)
                    }
                    .font(.system(size: 6 * k, weight: .semibold))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 7 * k)
                .padding(.top, (MiniMetrics.menuBar + 2) * k)
            }
        }
    }
}
