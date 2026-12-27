import ServiceManagement

/// "Open at login" through `SMAppService.mainApp`.
///
/// The system owns the truth. Register by default once, then respect any later choice
/// in the menu bar or macOS Login Items rather than enabling it again on every launch.
@Observable final class LaunchAtLogin {
    private static let defaultAppliedKey = "ni2.launchAtLogin.defaultApplied"
    private(set) var status: SMAppService.Status = .notRegistered
    /// The last register/unregister failure, shown under the toggle; nil after a success.
    private(set) var lastError: String?

    /// On while registered, including while the registration waits for the user's approval — the
    /// app did its part and the Settings row explains the missing step.
    var isEnabled: Bool {
        get { status == .enabled || status == .requiresApproval }
        set { setEnabled(newValue) }
    }

    /// Registered, but the user has to allow it in Login Items before it takes effect.
    var requiresApproval: Bool { status == .requiresApproval }

    init() {}

    /// Only the actual app's launch calls this, not previews or test models.
    func enableByDefault() {
        refresh(registerDefault: true)
    }

    /// Re-read in the background: the status is a synchronous request to the system's service
    /// manager (~20 ms on the main thread, measured in every Settings opening). At background
    /// priority, on the efficiency cores: nobody waits for it (20–37 ms of a performance core in
    /// every Settings opening otherwise, measured).
    func refresh() { refresh(registerDefault: false) }

    private func refresh(registerDefault: Bool) {
        // Finishing the initial registration takes priority over another status lookup.
        guard refreshTask == nil else { return }
        refreshTask = Task(priority: .background) { [weak self] in
            let current = await Self.readStatus()
            guard !Task.isCancelled, let self else { return }
            self.refreshTask = nil
            if current != self.status { self.status = current }
            guard registerDefault, Bundle.main.bundleURL.pathExtension == "app",
                  !UserDefaults.standard.bool(forKey: Self.defaultAppliedKey) else { return }
            if self.isEnabled {
                UserDefaults.standard.set(true, forKey: Self.defaultAppliedKey)
            } else {
                self.setEnabled(true)
            }
        }
    }

    @ObservationIgnored private var refreshTask: Task<Void, Never>?

    @concurrent private static func readStatus() async -> SMAppService.Status {
        SMAppService.mainApp.status
    }

    func openLoginItemsSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }

    private func setEnabled(_ enabled: Bool) {
        guard enabled != isEnabled else { return }
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            UserDefaults.standard.set(true, forKey: Self.defaultAppliedKey)
            lastError = nil
        } catch {
            lastError = error.localizedDescription
            Log.system.error("launch at login \(enabled ? "register" : "unregister", privacy: .public) failed: \(error.localizedDescription, privacy: .public)")
        }
        // At once: the switch the user just moved shows the outcome, not the old state for a moment.
        refreshTask?.cancel()
        refreshTask = nil
        let current = SMAppService.mainApp.status
        if current != status { status = current }
    }
}
