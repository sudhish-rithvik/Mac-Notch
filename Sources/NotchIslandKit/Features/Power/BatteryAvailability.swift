import Foundation

/// Whether this Mac has a battery, read once.
nonisolated enum BatteryAvailability {
    static let hasBattery = PowerMonitor.readIOKit().hasBattery
}
