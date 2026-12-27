import SwiftUI

/// The calendar page: one calendar over all of it. Today at the left with the month and its buttons, the month's days at the
/// right. ‹ and › go through the months; today's number, or the page closing, goes back to this one. Nothing is read: it is
/// the date alone.
struct CalendarTile: View {
    let size: CGSize
    let corners: RectangleCornerRadii

    @Environment(\.locale) private var locale
    @Environment(\.calendar) private var calendar
    @Environment(\.widgetDate) private var fixedDate
    /// Months from this one.
    @State private var offset: Int

    /// Its place on the board, and its plate.
    static let widget = IslandWidget(kind: .monthCalendar, frame: FixedIslandLayout.wholePage, options: [])

    init(size: CGSize, corners: RectangleCornerRadii, offset: Int = 0) {
        self.size = size
        self.corners = corners
        _offset = State(initialValue: offset)
    }

    var body: some View {
        let scale = WidgetZoom.scale(span: Self.widget.frame.size, size: size)
        let laid = WidgetZoom.laidSize(span: Self.widget.frame.size, size: size)
        Group {
            if let fixedDate {
                content(fixedDate)
            } else {
                PanelTimelineView(MidnightSchedule(calendar: calendar)) { content($0.date) }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(width: laid.width, height: laid.height)
        .scaleEffect(scale)
        .frame(width: max(size.width, 0), height: max(size.height, 0))
        .background { WidgetSurface(widget: Self.widget, size: size, accent: nil, corners: corners) }
        .whileShown {} stop: { offset = 0 }
    }

    private func content(_ now: Date) -> some View {
        let grid = Self.month(offset, from: now, calendar: calendar, locale: locale)
        return HStack(spacing: 20) {
            side(now, grid).frame(width: 138)
            days(grid)
        }
    }

    private func side(_ now: Date, _ grid: MonthGrid) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(grid.title)
                .font(.system(size: 15, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Spacer(minLength: 0)
            Button { offset = 0 } label: {
                VStack(alignment: .leading, spacing: -3) {
                    // Beside another month, that it is not a day of that one.
                    (offset == 0 ? Text(now, format: .dateTime.weekday(.wide)) : Text("Today"))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(MonthGridView.accent)
                    Text(now, format: .dateTime.day())
                        .font(.system(size: 42, weight: .semibold, design: .rounded))
                }
                .contentShape(.rect)
            }
            .buttonStyle(WidgetButtonPress())
            .help("Today")
            Spacer(minLength: 0)
            HStack(spacing: 8) {
                step("chevron.left", "Previous Month", -1)
                step("chevron.right", "Next Month", 1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func step(_ symbol: String, _ title: LocalizedStringKey, _ months: Int) -> some View {
        Button { offset += months } label: {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .bold))
                .frame(width: 26, height: 26)
                .background(.white.opacity(0.16), in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(WidgetButtonPress())
        .help(title)
        .accessibilityLabel(Text(title))
    }

    private func days(_ grid: MonthGrid) -> some View {
        GeometryReader { proxy in
            let row = proxy.size.height / CGFloat(grid.weeks.count + 1), type = min(max(row * 0.66, 9), 16)
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    ForEach(Array(grid.weekdays.enumerated()), id: \.offset) { _, name in
                        Text(verbatim: name)
                            .font(.system(size: type * 0.86, weight: .semibold))
                            .foregroundStyle(.tertiary)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                ForEach(Array(grid.weeks.enumerated()), id: \.offset) { _, week in
                    HStack(spacing: 0) {
                        ForEach(Array(week.enumerated()), id: \.offset) { column, day in
                            let isToday = day != nil && day == grid.today
                            Text(verbatim: day.map(String.init) ?? "")
                                .font(.system(size: type, weight: isToday ? .bold : .medium).monospacedDigit())
                                .foregroundStyle(isToday || !grid.weekend.contains(column) ? .primary : .secondary)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .background {
                                    if isToday { Capsule().fill(MonthGridView.accent).frame(width: max(row * 1.5, type * 2.2)).padding(.vertical, 0.5) }
                                }
                        }
                    }
                }
            }
        }
    }

    /// The month `offset` months from `now`'s; today is marked in its own only.
    nonisolated static func month(_ offset: Int, from now: Date, calendar: Calendar, locale: Locale) -> MonthGrid {
        let start = calendar.dateInterval(of: .month, for: now)?.start ?? now
        guard offset != 0, let date = calendar.date(byAdding: .month, value: offset, to: start) else { return MonthGrid(date: now, calendar: calendar, locale: locale) }
        var grid = MonthGrid(date: date, calendar: calendar, locale: locale)
        grid.today = nil
        return grid
    }
}
