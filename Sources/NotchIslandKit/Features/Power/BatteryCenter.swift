import Foundation
import Observation

/// The battery's details, for the battery page's figures: read only while someone holds a lease. They are read when the first
/// one arrives, unless nothing has changed since the last read, and again after a power change (at most every 30 s); the
/// watts flowing, which change without any power event, every five seconds while they are shown.
@Observable final class BatteryCenter {
    nonisolated enum Lease: Sendable { case details, power }

    /// Nil until a lease has been served, and on a desktop Mac.
    private(set) var details: BatteryDetails?

    static let detailsInterval: TimeInterval = 30
    static let powerInterval: TimeInterval = 5

    @ObservationIgnored private let source: @Sendable () -> BatteryDetails?
    @ObservationIgnored private let pause: TimeInterval
    @ObservationIgnored private var holders = 0
    @ObservationIgnored private var powerHolders = 0
    @ObservationIgnored private var powerTask: Task<Void, Never>?
    @ObservationIgnored private var readAt: Date?
    /// A power change came since the last read (or none was made): the next lease reads again.
    @ObservationIgnored private var isStale = true
    /// A read waiting for its turn after a power change.
    @ObservationIgnored private var waiting: Task<Void, Never>?

    /// - Parameters:
    ///   - detailsPause: at least this long between two reads after power changes.
    ///   - detailsSource: the details' read; tests count them.
    init(detailsPause: TimeInterval = BatteryCenter.detailsInterval,
         detailsSource: @escaping @Sendable () -> BatteryDetails? = BatteryDetails.read) {
        pause = detailsPause
        source = detailsSource
    }

    func start(power: PowerMonitor) {
        power.onRealReading = { [weak self] _, _ in self?.powerChanged() }
    }

    func acquire(_ lease: Lease) {
        holders += 1
        if holders == 1, isStale { read() }
        guard lease == .power else { return }
        powerHolders += 1
        guard powerTask == nil else { return }
        powerTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(Self.powerInterval), tolerance: .seconds(1))
                guard !Task.isCancelled, let self else { return }
                self.read()
            }
        }
    }

    func release(_ lease: Lease) {
        if lease == .power {
            powerHolders = max(powerHolders - 1, 0)
            if powerHolders == 0 {
                powerTask?.cancel()
                powerTask = nil
            }
        }
        holders = max(holders - 1, 0)
        if holders == 0 {
            waiting?.cancel()
            waiting = nil
        }
    }

    private func powerChanged() {
        isStale = true
        guard holders > 0 else { return }
        let wait = readAt.map { pause - Date().timeIntervalSince($0) } ?? 0
        guard wait > 0 else { return read() }
        guard waiting == nil else { return }
        waiting = Task { [weak self] in
            try? await Task.sleep(for: .seconds(wait), tolerance: .seconds(5))
            guard !Task.isCancelled, let self else { return }
            self.waiting = nil
            self.read()
        }
    }

    private func read() {
        readAt = Date()
        isStale = false
        let source = source
        Task.detached(priority: .utility) { [weak self] in
            let next = source()
            await self?.receive(next)
        }
    }

    private func receive(_ next: BatteryDetails?) {
        // Dropped when nobody waits for it any more: read again next time.
        guard holders > 0 else { return isStale = true }
        if next != details { details = next }
    }
}
