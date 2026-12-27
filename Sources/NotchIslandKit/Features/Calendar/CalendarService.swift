import AppKit
import Foundation
import Observation

/// One coming event, as the Up Next widget and Spotlight show it.
nonisolated struct CalendarEvent: Sendable, Hashable, Identifiable {
    var id: String
    var title: String
    var start: Date
    var end: Date
    var isAllDay: Bool
    var calendarID: String
    /// The calendar's colour.
    var red: Double
    var green: Double
    var blue: Double
    var location: String?
    /// The call it is held in, where it names one: what Join opens.
    var call: MeetingLink? = nil
    /// Declined by the user, or cancelled: nothing to get ready for.
    var isOff = false
    /// Its page on the web; nil: it has none.
    var link: URL? = nil
}

nonisolated extension CalendarEvent {
    /// The same meeting in two of the user's calendars, and each day of one that repeats, told apart: by its
    /// start and its call (or its title). An `id` is all of a repeating event's days'.
    var occurrence: String { "\(start.timeIntervalSinceReferenceDate)|\(call?.url.absoluteString ?? title)" }
}

nonisolated struct CalendarInfo: Sendable, Equatable, Identifiable {
    var id: String
    var title: String
}

/// The coming events, for the notices, the Up Next widget and Spotlight. No calendar is connected (asked for, Dec 27: the
/// calendar page is a plain calendar), so there are none and nothing is read or asked for. What shows events stays, for the
/// made-up ones of the demos and pictures.
@Observable final class CalendarService {
    nonisolated enum Access: Sendable, Equatable {
        case notDetermined, denied, granted
    }

    let access = Access.notDetermined
    let events: [CalendarEvent] = []
    let calendars: [CalendarInfo] = []

    /// Many, for a full calendar the user does not even show (matches, a team's) stands before their own events here.
    nonisolated static let limit = 120
    nonisolated static let allDayLimit = 24
    /// What Spotlight lists of them.
    nonisolated static let searchLimit = 12

    /// The first of them, whole days counted apart: a week of holidays and birthdays takes no meeting's place.
    nonisolated static func kept<Event>(_ events: [Event], isAllDay: (Event) -> Bool) -> [Event] {
        var (days, times) = (0, 0)
        return events.filter { event in
            if isAllDay(event) { days += 1; return days <= allDayLimit }
            times += 1
            return times <= limit
        }
    }

    /// The first `count` of `events` whose title has `query` (all of them for an empty one). Searched
    /// before it is cut: an event after the first dozen was not found by its name.
    nonisolated static func upcoming(_ events: [CalendarEvent], matching query: String, count: Int = searchLimit) -> [CalendarEvent] {
        let found = query.isEmpty ? events : events.filter { $0.title.localizedCaseInsensitiveContains(query) }
        return Array(found.prefix(count))
    }

    /// For the pictures in Settings: nothing is read.
    nonisolated static func samples(now: Date, calendar: Calendar = .current) -> [CalendarEvent] {
        let hour = calendar.dateInterval(of: .hour, for: now)?.end ?? now
        return [
            CalendarEvent(id: "1", title: String(localized: "Design Review"), start: hour, end: hour.addingTimeInterval(3600), isAllDay: false,
                          calendarID: "", red: 0.35, green: 0.62, blue: 1, location: nil, call: MeetingLink("https://zoom.us/j/1234567890")),
            CalendarEvent(id: "2", title: String(localized: "Lunch with Anna"), start: hour.addingTimeInterval(2 * 3600),
                          end: hour.addingTimeInterval(3 * 3600), isAllDay: false, calendarID: "", red: 1, green: 0.55, blue: 0.2, location: nil),
            CalendarEvent(id: "3", title: String(localized: "Gym"), start: hour.addingTimeInterval(6 * 3600),
                          end: hour.addingTimeInterval(7 * 3600), isAllDay: false, calendarID: "", red: 0.3, green: 0.8, blue: 0.45, location: nil),
            CalendarEvent(id: "4", title: String(localized: "Flight to Lisbon"), start: hour.addingTimeInterval(22 * 3600),
                          end: hour.addingTimeInterval(25 * 3600), isAllDay: false, calendarID: "", red: 0.8, green: 0.4, blue: 0.95, location: nil),
        ]
    }
}
