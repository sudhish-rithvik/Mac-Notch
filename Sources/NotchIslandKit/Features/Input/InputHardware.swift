import Foundation
import IOKit
import IOKit.hid
import IOKit.hidsystem

/// What `BuiltInInput` needs of the Mac; the tests have one of their own, so none of them ever switches the user's keyboard off.
protocol InputHardware: AnyObject {
    /// The built-in keyboard's own key mapping (`hidutil`'s `UserKeyMapping`), source to destination; nil without such a keyboard.
    func keyMapping() -> [KeyMapping]?
    /// Every key the built-in keyboard can send, its top row's and Fn's too.
    func allKeys() -> [UInt64]
    @discardableResult func setKeyMapping(_ mapping: [KeyMapping]) -> Bool
    /// macOS's "Ignore built-in trackpad when mouse or wireless trackpad is present"; nil where it cannot be read.
    var ignoresTrackpadWithMouse: Bool? { get }
    @discardableResult func setIgnoresTrackpadWithMouse(_ ignores: Bool) -> Bool
    /// Tells whether a mouse is connected, now and at each change, until stopped.
    func watchMouse(_ changed: @escaping (Bool) -> Void)
    func stopWatchingMouse()
}

/// One key sent as another, as `hidutil` writes it: the usage page in the upper 32 bits, the usage in the lower.
nonisolated struct KeyMapping: Codable, Sendable, Equatable {
    var from: UInt64
    var to: UInt64

    /// A key mapped to this sends nothing.
    static let nothing: UInt64 = 0x7_0000_0000
}

/// The Mac itself. The keyboard is told by its HID service, which needs no permission and leaves every other keyboard alone; the
/// trackpad by the switch System Settings ▸ Accessibility ▸ Pointer Control has, so macOS gives it back when the mouse goes.
final class MacInputHardware: InputHardware {
    private static let mappingKey = "UserKeyMapping" as CFString
    private static let source = "HIDKeyboardModifierMappingSrc", destination = "HIDKeyboardModifierMappingDst"

    // MARK: Keyboard

    private func withKeyboards<T>(_ body: ([IOHIDServiceClient]) -> T) -> T {
        // The services live as long as their client.
        let client = IOHIDEventSystemClientCreateSimpleClient(kCFAllocatorDefault)
        let services = IOHIDEventSystemClientCopyServices(client) as? [IOHIDServiceClient] ?? []
        let keyboards = services.filter {
            IOHIDServiceClientConformsTo($0, UInt32(kHIDPage_GenericDesktop), UInt32(kHIDUsage_GD_Keyboard)) != 0
                && (IOHIDServiceClientCopyProperty($0, kIOHIDBuiltInKey as CFString) as? NSNumber)?.boolValue == true
        }
        return withExtendedLifetime(client) { body(keyboards) }
    }

    func keyMapping() -> [KeyMapping]? {
        withKeyboards { keyboards in
            guard let keyboard = keyboards.first else { return nil }
            let pairs = IOHIDServiceClientCopyProperty(keyboard, Self.mappingKey) as? [[String: NSNumber]] ?? []
            return pairs.compactMap { pair in
                guard let from = pair[Self.source], let to = pair[Self.destination] else { return nil }
                return KeyMapping(from: from.uint64Value, to: to.uint64Value)
            }
        }
    }

    func allKeys() -> [UInt64] {
        withKeyboards { keyboards in
            let topRow = keyboards.first.flatMap { IOHIDServiceClientCopyProperty($0, "FnFunctionUsageMap" as CFString) as? String }
            return KeyboardKeys.all(topRow: topRow)
        }
    }

    func setKeyMapping(_ mapping: [KeyMapping]) -> Bool {
        let pairs = mapping.map { [Self.source: NSNumber(value: $0.from), Self.destination: NSNumber(value: $0.to)] }
        return withKeyboards { keyboards in
            !keyboards.isEmpty && keyboards.reduce(true) { IOHIDServiceClientSetProperty($1, Self.mappingKey, pairs as CFArray) && $0 }
        }
    }

    // MARK: Trackpad

    // Private (UniversalAccessCore), what System Settings itself calls: writing the preference alone never reaches the trackpad.
    private static let universalAccess = dlopen(
        "/System/Library/PrivateFrameworks/UniversalAccess.framework/Versions/A/Frameworks/UniversalAccessCore.framework/Versions/A/UniversalAccessCore",
        RTLD_LAZY)

    var ignoresTrackpadWithMouse: Bool? {
        typealias Get = @convention(c) () -> Bool
        guard let library = Self.universalAccess, let symbol = dlsym(library, "UAIgnoreTrackpadWhenExternalMouseEnabled") else { return nil }
        return unsafeBitCast(symbol, to: Get.self)()
    }

    func setIgnoresTrackpadWithMouse(_ ignores: Bool) -> Bool {
        typealias Set = @convention(c) (Bool) -> Void
        guard let library = Self.universalAccess, let symbol = dlsym(library, "UAIgnoreTrackpadWhenExternalMouseSetEnabled") else { return false }
        unsafeBitCast(symbol, to: Set.self)(ignores)
        return ignoresTrackpadWithMouse == ignores
    }

    // MARK: Mouse

    private var manager: IOHIDManager?
    private var mouseChanged: ((Bool) -> Void)?

    /// Only told which devices there are; none is opened, so nothing is asked of the user.
    func watchMouse(_ changed: @escaping (Bool) -> Void) {
        stopWatchingMouse()
        mouseChanged = changed
        let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        IOHIDManagerSetDeviceMatching(manager, [kIOHIDDeviceUsagePageKey: kHIDPage_GenericDesktop, kIOHIDDeviceUsageKey: kHIDUsage_GD_Mouse] as CFDictionary)
        let context = Unmanaged.passUnretained(self).toOpaque()
        let callback: IOHIDDeviceCallback = { context, _, _, _ in
            guard let context else { return }
            let address = UInt(bitPattern: context)
            // On the main run loop, where it is scheduled.
            MainActor.assumeIsolated {
                guard let pointer = UnsafeRawPointer(bitPattern: address) else { return }
                Unmanaged<MacInputHardware>.fromOpaque(pointer).takeUnretainedValue().tellMouse()
            }
        }
        IOHIDManagerRegisterDeviceMatchingCallback(manager, callback, context)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, callback, context)
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
        self.manager = manager
        tellMouse()
    }

    func stopWatchingMouse() {
        if let manager {
            IOHIDManagerRegisterDeviceMatchingCallback(manager, nil, nil)
            IOHIDManagerRegisterDeviceRemovalCallback(manager, nil, nil)
            IOHIDManagerUnscheduleFromRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
        }
        manager = nil
        mouseChanged = nil
    }

    private func tellMouse() {
        guard let manager else { return }
        let devices = IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice> ?? []
        mouseChanged?(devices.contains { (IOHIDDeviceGetProperty($0, kIOHIDBuiltInKey as CFString) as? NSNumber)?.boolValue != true })
    }
}

/// The keys a MacBook's keyboard sends.
nonisolated enum KeyboardKeys {
    private static func key(_ page: UInt64, _ usage: UInt64) -> UInt64 { page << 32 | usage }

    /// Letters to modifiers, Fn and what the top row does. `topRow` is the keyboard's own list of the latter (F-key, then its other
    /// use, each `0xPPPPUUUU`): it differs between Macs.
    static func all(topRow: String?) -> [UInt64] {
        var keys = Set((0x04...0xE7).map { key(0x07, $0) })
        // Fn (Globe), on either of Apple's pages.
        keys.formUnion([key(0xFF, 0x03), key(0xFF01, 0x03)])
        // Brightness, Mission Control, Launchpad, keyboard light.
        keys.formUnion([key(0xFF, 0x04), key(0xFF, 0x05), key(0xFF, 0x08), key(0xFF, 0x09)])
        keys.formUnion([0x01, 0x02, 0x04, 0x10, 0x20, 0x21].map { key(0xFF01, $0) })
        // Do Not Disturb; Spotlight, Dictation, brightness, playback, sound.
        keys.insert(key(0x01, 0x9B))
        keys.formUnion([0x6F, 0x70, 0xB3, 0xB4, 0xB5, 0xB6, 0xB7, 0xB8, 0xCD, 0xCF, 0xE2, 0xE9, 0xEA, 0x221, 0x29F, 0x2A0].map { key(0x0C, $0) })
        for field in topRow?.split(separator: ",") ?? [] {
            let digits = field.trimmingCharacters(in: .whitespaces).dropFirst(2)
            if let value = UInt64(digits, radix: 16), value > 0 { keys.insert(key(value >> 16, value & 0xFFFF)) }
        }
        return keys.sorted()
    }
}
