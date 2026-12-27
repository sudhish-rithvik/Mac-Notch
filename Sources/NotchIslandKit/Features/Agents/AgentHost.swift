import AppKit
import Darwin

/// The app an agent runs in: a terminal, an editor, Claude's own.
nonisolated struct AgentHost: Equatable, Sendable {
    /// 0: it does not run just now.
    var pid: pid_t
    var name: String
    var bundle = ""

    static let t3Bundle = "com.t3tools.t3code"
    static var thisMac: String { String(localized: "This Mac") }

    /// Up from Claude Code's process to the first app with windows; else (inside tmux, say) the app macOS says it was started from.
    @MainActor init?(process: pid_t, bundle: String) {
        var pid = process
        for _ in 0..<16 where pid > 1 {
            if let app = NSRunningApplication(processIdentifier: pid), app.activationPolicy == .regular { self.init(app); return }
            guard let parent = Self.parent(of: pid) else { break }
            pid = parent
        }
        guard !bundle.isEmpty, let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundle).first(where: { $0.activationPolicy == .regular })
        else { return nil }
        self.init(app)
    }

    init(pid: pid_t, name: String, bundle: String = "") { (self.pid, self.name, self.bundle) = (pid, name, bundle) }

    @MainActor private init(_ app: NSRunningApplication) { self.init(pid: app.processIdentifier, name: app.localizedName ?? "", bundle: app.bundleIdentifier ?? "") }

    /// T3 Code's app on this Mac, which shows the threads of other machines too; nil: there is none.
    @MainActor static var t3: AgentHost? {
        if let running = AgentHost(process: 0, bundle: t3Bundle) { return running }
        return NSWorkspace.shared.urlForApplication(withBundleIdentifier: t3Bundle) == nil ? nil : AgentHost(pid: 0, name: "T3 Code", bundle: t3Bundle)
    }

    @MainActor var isInFront: Bool { NSWorkspace.shared.frontmostApplication?.processIdentifier == pid }

    @MainActor func open() {
        let app = pid > 0 ? NSRunningApplication(processIdentifier: pid) : nil
        if let app, app.isHidden { app.unhide() }
        // The island is never the app in front, and macOS ignores `activate()` from one that is not: opened, as the Dock does it.
        guard let url = app?.bundleURL ?? (pid > 0 || bundle.isEmpty ? nil : NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle)) else { app?.activate(); return }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.addsToRecentItems = false
        NSWorkspace.shared.openApplication(at: url, configuration: configuration)
    }

    /// Started by a program inside an app (T3 Code, an editor's extension), which shows its questions: not by a script.
    static func isRunByApp(_ pid: pid_t) -> Bool {
        guard let parent = parent(of: pid), parent > 1 else { return false }
        var buffer = [CChar](repeating: 0, count: 4096)
        guard proc_pidpath(parent, &buffer, UInt32(buffer.count)) > 0 else { return false }
        return buffer.withUnsafeBufferPointer { String(cString: $0.baseAddress!) }.contains(".app/Contents/")
    }

    static func parent(of pid: pid_t) -> pid_t? {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size else { return nil }
        return pid_t(bitPattern: info.pbi_ppid)
    }
}
