import AppKit
import SwiftUI
import Testing
@testable import NotchIslandKit

struct CalendarTileTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    /// 31 January: a month on is February, not March; today is marked in its own month only.
    @Test func monthsFromTheLastDayOfOne() {
        let us = Locale(identifier: "en_US"), last = Date(timeIntervalSince1970: 1_801_396_800)
        func month(_ offset: Int) -> MonthGrid { CalendarTile.month(offset, from: last, calendar: calendar, locale: us) }
        #expect(month(0).title == "January 2027" && month(0).today == 31)
        #expect(month(1).title == "February 2027" && month(1).today == nil && month(1).weeks.flatMap { $0 }.compactMap { $0 }.count == 28)
        #expect(month(-1).title == "December 2026" && month(12).title == "January 2028")
    }
}

/// The calendar page in a month of six weeks and one of five: `NI_INSPECT=<folder> Scripts/test.sh --filter CalendarPictures` to look at it.
@MainActor struct CalendarPictures {
}
