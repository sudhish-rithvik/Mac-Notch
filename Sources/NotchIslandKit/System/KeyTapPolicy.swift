import Foundation
import ApplicationServices

/// Do not re-enable a timed-out event tap after Accessibility has been revoked.
nonisolated enum KeyTapPolicy {
    static func mayReenable(after type: CGEventType) -> Bool {
        type != .tapDisabledByTimeout || AXIsProcessTrusted()
    }
}
