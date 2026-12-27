import Foundation
import SwiftUI

/// Every midnight, from the last one on. Not every 86,400 seconds: the day the clocks change is an hour longer or shorter,
/// and today was marked an hour off from then on.
nonisolated struct MidnightSchedule: TimelineSchedule {
    let calendar: Calendar

    func entries(from startDate: Date, mode: TimelineScheduleMode) -> AnyIterator<Date> {
        var next: Date? = calendar.startOfDay(for: startDate)
        return AnyIterator {
            defer { next = next.flatMap { calendar.dateInterval(of: .day, for: $0)?.end } }
            return next
        }
    }
}

/// The days of a month in weeks, as a calendar page lays them out.
nonisolated struct MonthGrid: Equatable, Sendable {
    /// The weekdays' narrow names, from the calendar's first weekday.
    var weekdays: [String]
    /// The columns of the weekend's days.
    var weekend: Set<Int>
    /// Each week's days; nil before the month's first day and after its last.
    var weeks: [[Int?]]
    var today: Int?
    var title: String

    init(date: Date, calendar: Calendar, locale: Locale) {
        var calendar = calendar
        calendar.locale = locale
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let first = calendar.firstWeekday - 1
        weekdays = (0..<7).map { symbols[(first + $0) % 7] }
        let start = calendar.dateInterval(of: .month, for: date)?.start ?? date
        let count = calendar.range(of: .day, in: .month, for: date)?.count ?? 30
        let offset = (calendar.component(.weekday, from: start) - calendar.firstWeekday + 7) % 7
        weekend = Set((0..<7).filter { column in
            calendar.date(byAdding: .day, value: column - offset, to: start).map { calendar.isDateInWeekend($0) } ?? false
        })
        var cells: [Int?] = Array(repeating: nil, count: offset) + (1...count).map(Optional.init)
        while cells.count % 7 != 0 { cells.append(nil) }
        weeks = stride(from: 0, to: cells.count, by: 7).map { Array(cells[$0..<$0 + 7]) }
        today = calendar.component(.day, from: date)
        let style = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
        title = start.formatted(style.month(.wide).year())
    }
}
