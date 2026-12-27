import Foundation

/// What the timer's ruler sets: whole minutes, 1 to 120.
nonisolated enum TimerDraft {
    static let range = 1...120

    /// The whole minutes nearest to `duration`.
    static func minutes(_ duration: TimeInterval) -> Int {
        guard duration.isFinite else { return range.lowerBound }
        return Int(min(max((duration / 60).rounded(), Double(range.lowerBound)), Double(range.upperBound)))
    }
}
