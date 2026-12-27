import AppKit
import SwiftUI

/// The trackpad's small click as a slider is dragged: one at each of its own steps (every 10 ms on a
/// delay), or at every percent of its range where it has none (asked for, Dec 14, on every slider).
///
/// A slider moves to the next step only once the pointer is `hysteresis` of a step past the middle
/// between the two (`settled`): a finger creeping along a step's edge jittered over it, and the
/// value and the click flipped back and forth several times for one step the eye saw (asked for,
/// Dec 14: "it vibrates more often than it clicks"). The pulse goes through `Haptics` (the Haptic
/// feedback setting, its limit for slider steps).
@MainActor
enum SliderTicks {
    /// How far past the middle between two steps the pointer has to go, in steps.
    nonisolated static let hysteresis = 0.25

    /// The step the slider being moved is on, and when it last moved: a drag can write again before
    /// the view is drawn again (its getter still reading the value from before).
    private static var last: (lower: Double, upper: Double, step: Double, index: Int, time: TimeInterval)?

    /// The step a value is on: the nearest one, so a value snapped to a step is on it exactly.
    nonisolated static func index(of value: Double, in range: ClosedRange<Double>, step: Double) -> Int {
        guard step > 0, range.upperBound > range.lowerBound else { return 0 }
        let clamped = min(max(value, range.lowerBound), range.upperBound)
        return Int(((clamped - range.lowerBound) / step).rounded())
    }

    /// A slider's own step, the one its value moves by (10 ms on a delay, 1 pt on a size: asked
    /// for, Dec 14), or a hundredth of its range where it has none. Never finer than a thousandth of
    /// the range: no slider is that fine, and the trackpad would only buzz.
    nonisolated static func step(for range: ClosedRange<Double>, own: Double?) -> Double {
        let span = range.upperBound - range.lowerBound
        guard let own, own > 0 else { return span / 100 }
        return max(own, span / 1000)
    }

    /// The step a slider is on with the pointer at `position` (in steps from its start), having been
    /// on `committed`: the nearest step, but a neighbour only once the pointer is `hysteresis` past
    /// the middle between them. A jump further goes straight there.
    nonisolated static func settled(_ position: Double, committed: Int) -> Int {
        let nearest = Int(position.rounded())
        guard nearest != committed, abs(position - Double(committed)) >= 0.5 + hysteresis else { return committed }
        return nearest
    }

    /// A drag of a drawn slider begins (the volume picture, a ring, a dial, a bar): its step is
    /// read from its value, not from the slider dragged before it.
    static func began() {
        last = nil
    }

    /// A drawn slider dragged to `raw` while showing `current`: the value of the step it settles on,
    /// with the trackpad's click, or nil while it stays on its step (`settled`) — set nothing then.
    /// The value moves with the click and only with it, as `StepSlider`'s does — but for the press's own
    /// jump to the pointer (the first after `began`): the trackpad has clicked for that itself.
    static func settle(from current: Double, to raw: Double, in range: ClosedRange<Double>, step ownStep: Double? = nil) -> Double? {
        guard range.upperBound > range.lowerBound else { return nil }
        let steps = SliderSteps(range: range, step: step(for: range, own: ownStep))
        let now = ProcessInfo.processInfo.systemUptime
        let isPress = last == nil
        let committed: Int
        if let last, last.lower == range.lowerBound, last.upper == range.upperBound, last.step == steps.step,
           now - last.time < 0.5 {
            committed = last.index
        } else {
            committed = steps.index(of: current)
        }
        let next = min(max(settled(steps.position(of: raw), committed: committed), 0), steps.count)
        last = (range.lowerBound, range.upperBound, steps.step, next, now)
        guard next != committed else { return nil }
        if !isPress { Haptics.current?.play(.step) }
        return steps.value(next)
    }
}

/// The steps of a range: `count` of them past its start, the last one its end (on the grid or not).
nonisolated struct SliderSteps: Equatable {
    let range: ClosedRange<Double>
    let step: Double

    var count: Int {
        guard step > 0, range.upperBound > range.lowerBound else { return 0 }
        let steps = (range.upperBound - range.lowerBound) / step
        // On the grid within rounding: that many; off it, one more, which is the end itself.
        return abs(steps - steps.rounded()) < 1e-6 ? Int(steps.rounded()) : Int(steps.rounded(.up))
    }

    func value(_ index: Int) -> Double {
        min(range.lowerBound + Double(min(max(index, 0), count)) * step, range.upperBound)
    }

    func index(of value: Double) -> Int {
        min(SliderTicks.index(of: value, in: range, step: step), count)
    }

    /// Where `value` lies, in steps from the start.
    func position(of value: Double) -> Double {
        guard step > 0 else { return 0 }
        return (min(max(value, range.lowerBound), range.upperBound) - range.lowerBound) / step
    }
}
