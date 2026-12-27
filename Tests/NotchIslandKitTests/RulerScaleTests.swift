import SwiftUI
import Testing
@testable import NotchIslandKit

/// The live ruler's scale: which value is under the marker at an offset, and where a value rests.
@MainActor struct RulerScaleTests {
    private func scale(first: Int) -> RulerScrollView.Scale {
        RulerScrollView.Scale(first: first, isEditable: true, tint: Color.Resolved(red: 1, green: 0.6, blue: 0.2))
    }

    @Test func theValueUnderTheMarkerIsTheNearestTick() {
        let minutes = scale(first: 1)
        let spacing = TimerRuler.tickSpacing
        #expect(minutes.value(at: 0) == 1)
        #expect(minutes.value(at: spacing * 0.49) == 1)
        #expect(minutes.value(at: spacing * 0.5) == 2)
        #expect(minutes.value(at: spacing * 4) == 5)
        #expect(minutes.offset(of: 5) == spacing * 4)
    }

    @Test func pastItsEndsItStaysOnTheLastValue() {
        // The rubber band pulls the scale past its ends: the value does not follow.
        let ruler = scale(first: 1), last = ruler.range.upperBound
        #expect(ruler.value(at: -30) == 1)
        #expect(ruler.value(at: ruler.offset(of: last) + 40) == last)
        // Landmarks under the first value it settles on are no values of its own.
        #expect(scale(first: 1).value(at: -TimerRuler.tickSpacing) == 1)
    }

    @Test func aMomentumEndsOnAWholeTick() {
        let minutes = scale(first: 1)
        for proposed in stride(from: CGFloat(-20), through: 1000, by: 3.7) {
            let rest = minutes.offset(of: minutes.value(at: proposed))
            #expect(rest.truncatingRemainder(dividingBy: TimerRuler.tickSpacing) == 0)
            #expect(rest >= 0 && rest <= minutes.offset(of: minutes.range.upperBound))
            if proposed >= 0, proposed <= minutes.offset(of: minutes.range.upperBound) { #expect(abs(rest - proposed) <= TimerRuler.tickSpacing / 2) }
        }
    }
}
