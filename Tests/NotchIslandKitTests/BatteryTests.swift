import Foundation
import SwiftUI
import Synchronization
import Testing
@testable import NotchIslandKit

@Suite struct BatteryDetailsTests {

    /// The development Mac on 29 September 2026 (MacBook, bq40z651, charging on a 65 W charger):
    /// `ioreg -r -c AppleSmartBattery` gave these values, and `system_profiler SPPowerDataType`
    /// said "Cycle Count: 38", "Condition: Normal", "Maximum Capacity: 100%". As an app sees them:
    /// no top-level capacities, no temperature and no permanent failure status.
    private let thisMac: [String: Any] = [
        "CycleCount": 38,
        "DesignCycleCount9C": 1000,
        "Voltage": 13285,
        "Amperage": 725,
        "InstantAmperage": 725,
        "AvgTimeToFull": 23,
        "AvgTimeToEmpty": 65535,
        "CurrentCapacity": 98,
        "MaxCapacity": 100,
        "BatteryData": [
            "DesignCapacity": 6249, "NominalChargeCapacity": 6460, "FullChargeCapacity": 6308,
            "AvgTimeToEmpty": 65535, "MaxCapacity": 100, "CurrentCapacity": 98,
        ] as [String: Any],
        "PowerTelemetryData": ["SystemLoad": 8149] as [String: Any],
    ]

    /// A MacBook Air M5 on 30 September 2026 (bq40z651, 58 cycles, charging on a 65 W charger):
    /// `system_profiler SPPowerDataType` said "Maximum Capacity: 98%", which neither candidate gives
    /// (nominal 4591 / 4629 is 99 %, full charge 4464 / 4629 is 96 %), so macOS's figure is taken.
    /// The gauge shows no temperature here; the pack below it does (2969: 29.69 °C).
    private let macBookAirM5: [String: Any] = [
        "CycleCount": 58,
        "DesignCycleCount9C": 1000,
        "Voltage": 12520,
        "Amperage": 3537,
        "AvgTimeToEmpty": 65535,
        "CurrentCapacity": 61,
        "MaxCapacity": 100,
        "BatteryData": [
            "DesignCapacity": 4629, "NominalChargeCapacity": 4591, "FullChargeCapacity": 4464,
            "AvgTimeToEmpty": 65535, "MaxCapacity": 100, "CurrentCapacity": 61,
        ] as [String: Any],
    ]
    private let macBookAirM5Pack: [String: Any] = ["Temperature": 2969, "VirtualTemperature": 2969, "DesignCapacity": 4629]

    @Test func thisMacsReadingMatchesSystemInformation() {
        let details = BatteryDetails(properties: thisMac)
        #expect(details.maximumCapacityPercent == 100 && details.condition == .normal)
        #expect(abs((details.chargeWatts ?? 0) - 9.631) < 0.001)
        #expect(details.systemDrawWatts == 8.149)
    }

    /// Nominal over design capacity, not the full charge's (85 %), which moves from one charge to the next.
    @Test func maximumCapacityFollowsTheNominalCapacity() {
        var worn = thisMac
        worn["BatteryData"] = ["DesignCapacity": 6249, "NominalChargeCapacity": 5100, "FullChargeCapacity": 5300, "MaxCapacity": 100]
        worn["PermanentFailureStatus"] = 4
        let details = BatteryDetails(properties: worn)
        #expect(details.maximumCapacityPercent == 82 && details.condition == .serviceRecommended(4))
        // macOS's own figure comes first where it gives one.
        #expect(BatteryDetails(properties: worn, systemMaximumCapacity: 98).maximumCapacityPercent == 98)
    }

    @Test func systemInformationsFigureIsParsedAndKeptForADay() throws {
        let json = #"{"SPPowerDataType":[{"_name":"spbattery_information","sppower_battery_health_info":{"sppower_battery_cycle_count":58,"sppower_battery_health":"Good","sppower_battery_health_maximum_capacity":"98%"}}]}"#
        #expect(SystemBatteryHealth.parse(json) == 98)
        #expect(SystemBatteryHealth.parse(#"{"SPPowerDataType":[{"_name":"spbattery_information"}]}"#) == nil)
        #expect(SystemBatteryHealth.parse("not json") == nil)

        let defaults = try #require(UserDefaults(suiteName: "SystemBatteryHealthTests-\(UUID().uuidString)"))
        var reads = 0
        let start = Date(timeIntervalSince1970: 1_790_000_000)
        func read(_ cycles: Int, at date: Date) -> Int? {
            SystemBatteryHealth.maximumCapacity(cycleCount: cycles, defaults: defaults, now: date) {
                reads += 1
                return 98
            }
        }
        #expect(read(58, at: start) == 98)
        #expect(read(58, at: start.addingTimeInterval(3600)) == 98)
        #expect(reads == 1, "kept within the day")
        #expect(read(59, at: start.addingTimeInterval(7200)) == 98)
        #expect(reads == 2, "read again after a cycle")
        #expect(read(59, at: start.addingTimeInterval(7200 + 25 * 3600)) == 98)
        #expect(reads == 3, "read again after a day")
    }

}

@Suite struct BatteryWidgetTimeTests {
    private func state(charging: Bool = false, plugged: Bool = false, charged: Bool = false, minutes: Int? = nil) -> PowerState {
        PowerState(hasBattery: true, level: 80, isCharging: charging, isPluggedIn: plugged, isCharged: charged,
                   minutesRemaining: minutes, isLowPowerMode: false)
    }

    /// The time left alone is never blank on power: charging, charged, or waiting to charge.
    @Test @MainActor func onPowerItSaysWhatTheBatteryDoes() {
        #expect(BatteryWidget.remaining(state(charging: true, plugged: true)) == "Charging")
        #expect(BatteryWidget.remaining(state(plugged: true, charged: true)) == "Charged")
        #expect(BatteryWidget.remaining(state(plugged: true)) == "On Hold")
        #expect(BatteryWidget.remaining(state(minutes: 192)) == "3h 12m left")
        #expect(BatteryWidget.remaining(state(minutes: 192), short: true) == "3h 12m")
        // Off the charger, before the system has an estimate: never blank.
        #expect(BatteryWidget.remaining(state()) == "Calculating")
        #expect(BatteryWidget.remaining(state(), short: true) == "Calculating")
    }
}
