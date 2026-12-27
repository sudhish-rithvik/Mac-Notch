import Foundation

/// The battery's health and the power flowing through it: what the battery page and its widgets
/// show beyond the level. Read from the gauge (`BatteryProbe`) and the adapter, off the main
/// thread; `BatteryCenter` decides when.
///
/// On macOS 27 an app sees fewer of the gauge's keys than root does: the permanent failure status
/// and the top-level capacities are absent on Apple silicon, so the capacities come from `BatteryData`.
nonisolated struct BatteryDetails: Sendable, Equatable {
    nonisolated enum Condition: Sendable, Equatable {
        case normal
        /// The gauge reports a permanent failure (its status code): System Settings says "Service
        /// Recommended".
        case serviceRecommended(Int)
    }

    /// System Settings' "Maximum Capacity": macOS's own figure (`SystemBatteryHealth`), else nominal
    /// over design capacity, at most 100.
    var maximumCapacityPercent: Int?
    var condition: Condition
    /// Watts flowing into the battery; nil unless it is charging.
    var chargeWatts: Double?
    /// The whole Mac's draw in watts: the power telemetry's system load, else the battery's own
    /// output (on battery only).
    var systemDrawWatts: Double?

    /// The IOKit reads, and macOS's maximum capacity (cached for a day); nil without a battery.
    static func read() -> BatteryDetails? {
        guard let properties = BatteryProbe.properties() else { return nil }
        let cycles = BatteryProbe.signed(properties["CycleCount"])
        return BatteryDetails(properties: properties, systemMaximumCapacity: SystemBatteryHealth.maximumCapacity(cycleCount: cycles))
    }

    /// - Parameters:
    ///   - properties: `AppleSmartBattery`'s registry properties.
    ///   - systemMaximumCapacity: the percentage System Settings shows, when macOS gave it.
    init(properties: [String: Any], systemMaximumCapacity: Int? = nil) {
        let data = properties["BatteryData"] as? [String: Any] ?? [:]
        func value(_ key: String) -> Int? { BatteryProbe.signed(data[key] ?? properties[key]) }

        let designCapacity = value("DesignCapacity")
        let heldCapacity = value("NominalChargeCapacity") ?? BatteryProbe.signed(data["FullChargeCapacity"] ?? properties["AppleRawMaxCapacity"])
        // Apple silicon pins `MaxCapacity` at 100, and no key an app can read gives System
        // Settings' figure on every Mac: on a MacBook Air M5 (bq40z651, 58 cycles) it says 98 %
        // while nominal over design is 4591 / 4629 mAh (99 %) and full charge over design 4464 /
        // 4629 (96 %). So macOS's own figure is taken where it gives one, and nominal over design
        // (the one that matched on a MacBook Pro at 38 cycles) stands in otherwise.
        if let systemMaximumCapacity {
            maximumCapacityPercent = min(max(systemMaximumCapacity, 0), 100)
        } else if let design = designCapacity, design > 0, let held = heldCapacity {
            maximumCapacityPercent = min(100, Int((Double(held) / Double(design) * 100).rounded()))
        }
        let failure = BatteryProbe.signed(properties["PermanentFailureStatus"]) ?? 0
        condition = failure == 0 ? .normal : .serviceRecommended(failure)

        let millivolts = BatteryProbe.signed(properties["Voltage"])
        let amperage = BatteryProbe.signed(properties["InstantAmperage"] ?? properties["Amperage"])
        if let millivolts, let amperage, amperage > 0 {
            chargeWatts = Double(millivolts) * Double(amperage) / 1_000_000
        }
        let telemetry = properties["PowerTelemetryData"] as? [String: Any]
        let systemLoad = BatteryProbe.signed(telemetry?["SystemLoad"]).map(Double.init)
        systemDrawWatts = (systemLoad ?? BatteryProbe.systemDrawMW(properties)).map { $0 / 1000 }
    }
}
