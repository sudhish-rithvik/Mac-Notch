import Testing
@testable import NotchIslandKit

/// Volume and brightness cards go by themselves (asked for, Dec 14): after their time, 3 s later with
/// the pointer on the card, and never while the pointer is on the slider or dragging it.
@Suite struct BannerLingerTests {
    private let t0 = ContinuousClock.now

    @Test func goesAtItsTimeUntouched() {
        var s = BannerSchedule()
        s.post(.power(.connected), duration: .seconds(2), now: t0)
        #expect(s.expiresAt == t0 + .seconds(2))
        #expect(s.expire(now: t0 + .seconds(2)) == .power(.connected))
    }

    @Test func pointerOnTheCardGoesThreeSecondsLater() {
        var s = BannerSchedule()
        s.post(.power(.charged), duration: .seconds(2), now: t0)
        s.linger()
        s.linger()
        #expect(s.expiresAt == t0 + .seconds(2) + BannerSchedule.cardLinger)
        #expect(s.expire(now: t0 + .seconds(4)) == nil)
        #expect(s.expire(now: t0 + .seconds(5)) == .power(.charged))
    }

    @Test func aNewCardDoesNotLinger() {
        var s = BannerSchedule()
        s.post(.power(.connected), duration: .seconds(2), now: t0)
        s.linger()
        s.post(.timerFinished, duration: .seconds(2), now: t0)
        #expect(!s.lingers)
        #expect(s.expiresAt == t0 + .seconds(2))
    }

}
