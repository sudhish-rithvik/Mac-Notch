import AppKit

/// The permissions the app asks for at its first launch: where each lives in System Settings, and its current answer, read
/// without showing a prompt.
nonisolated enum PermissionKind: String, CaseIterable, Identifiable, Sendable {
    case accessibility
    case systemAudio

    var id: String { rawValue }

    /// macOS 27.3 and later: Accessibility is given in another list, by hand (`OverrideLabels`).
    static let isAccessibilityByHand: Bool = if #available(macOS 27.3, *) { true } else { false }

    /// The anchor of its list in Privacy & Security.
    var pane: String {
        switch self {
        case .accessibility: "Privacy_Accessibility"
        case .systemAudio: "Privacy_AudioCapture"
        }
    }

    @MainActor func openSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") {
            NSWorkspace.shared.open(url)
        }
    }
}

/// One permission's answer.
nonisolated enum PermissionStatus: Sendable, Equatable {
    case allowed
    case denied
    /// Never asked: the first request shows macOS's prompt.
    case notAsked
    /// Cannot be read without asking (an app that is not running, an unknown service).
    case unknown

    var isAllowed: Bool { self == .allowed }
}

/// The answers, read without prompting.
@MainActor enum PermissionProbe {
    static func status(_ kind: PermissionKind) -> PermissionStatus {
        switch kind {
        case .accessibility: AXIsProcessTrusted() ? .allowed : .denied
        case .systemAudio: preflight("kTCCServiceAudioCapture")
        }
    }

    /// TCC's own answer for services without a public check (`TCCAccessPreflight`, private):
    /// 0 granted, 1 denied, otherwise not decided. Absent, the answer is unknown.
    private static func preflight(_ service: String) -> PermissionStatus {
        typealias Preflight = @convention(c) (CFString, CFDictionary?) -> Int32
        guard let symbol = dlsym(tcc, "TCCAccessPreflight") else { return .unknown }
        switch unsafeBitCast(symbol, to: Preflight.self)(service as CFString, nil) {
        case 0: return .allowed
        case 1: return .denied
        default: return .notAsked
        }
    }

    /// macOS's question for the system's sound, shown at once instead of with the first song (`TCCAccessRequest`, private). Absent, the first
    /// song asks, as ever.
    static func requestSystemAudio() {
        typealias Request = @convention(c) (CFString, CFDictionary?, @escaping @convention(block) @Sendable (Bool) -> Void) -> Void
        guard let symbol = dlsym(tcc, "TCCAccessRequest") else { return }
        unsafeBitCast(symbol, to: Request.self)("kTCCServiceAudioCapture" as CFString, nil) { _ in }
    }

    private static let tcc = dlopen("/System/Library/PrivateFrameworks/TCC.framework/TCC", RTLD_LAZY)
}
