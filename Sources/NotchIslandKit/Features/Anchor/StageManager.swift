import Foundation

/// Stage Manager: its switch is WindowManager's `GloballyEnabled`.
nonisolated enum StageManager {
    private static var domain: CFString { "com.apple.WindowManager" as CFString }
    private static var key: CFString { "GloballyEnabled" as CFString }

    static var isEnabled: Bool {
        CFPreferencesAppSynchronize(domain)
        return CFPreferencesCopyAppValue(key, domain) as? Bool ?? false
    }
}
