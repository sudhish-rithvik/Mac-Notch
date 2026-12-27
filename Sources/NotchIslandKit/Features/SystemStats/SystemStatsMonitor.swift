import Darwin
import Foundation

/// Processor, graphics and memory load for the System and Memory widgets.
///
/// Energy: nothing runs unless one of them is on screen (`startObserving` / `stopObserving` count them); then one Mach call
/// each every two seconds, with a generous timer tolerance so the wake-ups coalesce with the system's. The graphics
/// processor is read only while a widget shows it.
@Observable final class SystemStatsMonitor {
    /// 0…1 of all cores since the previous sample.
    private(set) var cpu: Double = 0
    /// 0…1 of the graphics processor's time (nil until read, or where the Mac does not say).
    private(set) var gpu: Double?
    /// 0…1 of physical memory in use, as Activity Monitor's "Memory Used" (`memoryUsedBytes`).
    private(set) var memory: Double = 0
    /// The same in bytes (nil until read), for the Memory widget; changes of under 8 MB are left out.
    private(set) var memoryBytes: UInt64?
    /// Memory moved out to disk (`vm.swapusage`, as Activity Monitor's "Swap Used"); nil until
    /// read. Changes of under 8 MB are left out, but never the step to or from none.
    private(set) var swapBytes: UInt64?
    /// macOS's own memory pressure (`kern.memorystatus_vm_pressure_level`), read with memory.
    private(set) var memoryPressure: MemoryPressure = .normal
    let physicalMemory = ProcessInfo.processInfo.physicalMemory

    static let interval: TimeInterval = 2
    /// What a widget on screen needs besides the processor and memory.
    struct Needs: OptionSet, Hashable, Sendable {
        let rawValue: Int
        /// The graphics processor's load.
        static let gpu = Needs(rawValue: 1)
    }

    @ObservationIgnored private var observers = 0
    @ObservationIgnored private var gpuObservers = 0
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var previousTicks: (busy: UInt64, total: UInt64)?

    func startObserving(_ needs: Needs = []) {
        observers += 1
        if needs.contains(.gpu) { gpuObservers += 1 }
        guard timer == nil else { return }
        sample()
        let timer = Timer(timeInterval: Self.interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.sample() }
        }
        timer.tolerance = Self.interval / 2
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stopObserving(_ needs: Needs = []) {
        observers = max(0, observers - 1)
        if needs.contains(.gpu) { gpuObservers = max(0, gpuObservers - 1) }
        guard observers == 0 else { return }
        timer?.invalidate()
        timer = nil
        previousTicks = nil
    }

    private func sample() {
        if let ticks = Self.cpuTicks() {
            if let previous = previousTicks, ticks.total > previous.total {
                let value = min(max(Double(ticks.busy - previous.busy) / Double(ticks.total - previous.total), 0), 1)
                if abs(value - cpu) > 0.005 { cpu = value }
            }
            previousTicks = ticks
        }
        if gpuObservers > 0, let value = GPUStats.utilization() {
            if gpu.map({ abs(value - $0) > 0.005 }) ?? true { gpu = value }
        }
        if let bytes = Self.memoryUsedBytes() {
            if memoryBytes.map({ max($0, bytes) - min($0, bytes) >= Self.memoryStep }) ?? true { memoryBytes = bytes }
            if physicalMemory > 0 {
                let used = min(max(Double(bytes) / Double(physicalMemory), 0), 1)
                if abs(used - memory) > 0.005 { memory = used }
            }
        }
        // Swap and pressure at every reading too: when memory runs out is when they matter.
        if let swap = Self.swapUsedBytes(), swapBytes.map({ Self.swapChanged(from: $0, to: swap) }) ?? true { swapBytes = swap }
        let pressure = MemoryPressure.current()
        if pressure != memoryPressure { memoryPressure = pressure }
    }

    /// A swap reading worth showing: 8 MB or more from the last, or to or from none.
    nonisolated static func swapChanged(from old: UInt64, to new: UInt64) -> Bool {
        (old == 0) != (new == 0) || max(old, new) - min(old, new) >= memoryStep
    }

    /// Swap in use, in bytes (`sysctl vm.swapusage`).
    nonisolated static func swapUsedBytes() -> UInt64? {
        var usage = xsw_usage()
        var size = MemoryLayout<xsw_usage>.size
        guard sysctlbyname("vm.swapusage", &usage, &size, nil, 0) == 0 else { return nil }
        return usage.xsu_used
    }

    /// Busy and total ticks over all cores (user + system + nice are busy; idle is not).
    nonisolated static func cpuTicks() -> (busy: UInt64, total: UInt64)? {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        let user = UInt64(info.cpu_ticks.0), system = UInt64(info.cpu_ticks.1)
        let idle = UInt64(info.cpu_ticks.2), nice = UInt64(info.cpu_ticks.3)
        let busy = user + system + nice
        return (busy, busy + idle)
    }

    nonisolated static let memoryStep: UInt64 = 8 << 20

    /// Memory in use, as Activity Monitor's "Memory Used": all of physical memory but the free
    /// pages and the cached files (file-backed and purgeable pages). The kernel's free count takes
    /// in the speculative pages, which the file-backed count holds already, so they are taken out
    /// of it (as `vm_stat`'s "Pages free"). App + wired + compressed — what this read before
    /// December 2 — leaves out the pages on no queue (the kernel's own, the compressor's overhead,
    /// the memory tags'): 0.65–0.73 GB too little on a 16 GB M5 (10.21 against Activity Monitor's
    /// 10.94 GB; 12.42 against 13.08 with 3 GB held). This reads 10.81 and 13.03 there.
    nonisolated static func memoryUsedBytes() -> UInt64? {
        var info = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        var pageSize: vm_size_t = 0
        host_page_size(mach_host_self(), &pageSize)
        let page = UInt64(pageSize)
        return memoryUsed(physical: ProcessInfo.processInfo.physicalMemory, free: UInt64(info.free_count) * page,
                          speculative: UInt64(info.speculative_count) * page,
                          cached: (UInt64(info.external_page_count) + UInt64(info.purgeable_count)) * page)
    }

    /// Physical memory less the truly free pages (free less speculative) and the cached files.
    nonisolated static func memoryUsed(physical: UInt64, free: UInt64, speculative: UInt64, cached: UInt64) -> UInt64 {
        let unused = (free > speculative ? free - speculative : 0) + cached
        return physical > unused ? physical - unused : 0
    }
}

/// macOS's memory pressure, as Activity Monitor's Memory Pressure graph colours it: normal (green),
/// warning (yellow: memory is being compressed and swapped), critical (red: it has run out).
nonisolated enum MemoryPressure: Int, Sendable {
    case normal = 1, warning = 2, critical = 4

    static func current() -> MemoryPressure {
        var level: Int32 = 0
        var size = MemoryLayout<Int32>.size
        guard sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &size, nil, 0) == 0 else { return .normal }
        return MemoryPressure(level: level)
    }

    init(level: Int32) {
        self = level >= 4 ? .critical : level >= 2 ? .warning : .normal
    }
}
