import Foundation
import IOKit

/// The battery as its gauge reports it (`AppleSmartBattery` in the I/O Registry).
nonisolated enum BatteryProbe {
    static func properties() -> [String: Any]? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        var unmanaged: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(service, &unmanaged, kCFAllocatorDefault, 0) == KERN_SUCCESS,
              let dictionary = unmanaged?.takeRetainedValue() as? [String: Any] else { return nil }
        return dictionary
    }

    /// The gauge's amperage is a signed 64-bit value stored unsigned.
    static func signed(_ value: Any?) -> Int? {
        if let number = value as? NSNumber { return Int(truncatingIfNeeded: number.int64Value) }
        return nil
    }

    /// The whole Mac's draw from the battery, in milliwatts; nil while charging or without a battery.
    static func systemDrawMW(_ properties: [String: Any]? = properties()) -> Double? {
        guard let properties,
              let volts = signed(properties["Voltage"]), let amps = signed(properties["InstantAmperage"] ?? properties["Amperage"]),
              amps < 0 else { return nil }
        return Double(volts) * Double(-amps) / 1000
    }
}
