import AudioToolbox
import CoreAudio
import os

/// Thin, typed wrappers over the AudioObject C API. Called off the main thread.
nonisolated enum HAL {
    /// Still among the system's devices: asking a device that has gone anything logs a HAL error.
    static func isAlive(_ object: AudioObjectID) -> Bool {
        guard object != kAudioObjectUnknown else { return false }
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDevices, mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        let system = AudioObjectID(kAudioObjectSystemObject)
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr, size > 0 else { return false }
        var devices = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &devices) == noErr else { return false }
        return devices.contains(object)
    }
}
