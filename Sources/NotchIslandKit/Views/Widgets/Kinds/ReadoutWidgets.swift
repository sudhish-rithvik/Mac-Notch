import SwiftUI

// The widgets built on the readout (`ReadingWidget`): the battery's health and the power flowing, the memory in use, the
// free disk space and the chip's temperature. Each reads only while it is shown.

/// How readouts write what they read.
enum Readouts {
    /// Where there is nothing to read: a short dash, the long one is a bar across a widget.
    static let nothing = "–"

    /// `text` with one narrow gap between its last figure and its unit, however the system writes the two ("42W", "46°C", "9 GB"):
    /// as the layout knows it by (`TextSlot.unit`). The degree sign brings some of its gap with it.
    static func spaced(_ text: String) -> String {
        guard let last = text.lastIndex(where: \.isNumber) else { return text }
        let figures = text[...last], unit = text[text.index(after: last)...].trimmingCharacters(in: .whitespaces)
        return unit.contains(where: \.isLetter) ? "\(figures)\(unit.hasPrefix("°") ? "\u{202f}" : "\u{a0}")\(unit)" : text
    }

    /// The decimals `value` is read with: two figures say all of it at a glance.
    static func decimals(_ value: Double) -> Int { abs(value) >= 9.95 ? 0 : 1 }

    /// In the unit the locale measures in (Fahrenheit in the US).
    static func temperature(_ celsius: Double, locale: Locale) -> String {
        let unit: UnitTemperature = locale.measurementSystem == .us ? .fahrenheit : .celsius
        return spaced(Measurement(value: celsius, unit: UnitTemperature.celsius).converted(to: unit)
            .formatted(.measurement(width: .narrow, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(0)))
                .locale(locale)))
    }

    static func watts(_ value: Double, locale: Locale) -> String {
        spaced(Measurement(value: value, unit: UnitPower.watts)
            .formatted(.measurement(width: .narrow, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(decimals(value))))
                .locale(locale)))
    }

    /// `value` bytes in the unit it is read in, as `decimals` has them.
    static func bytes(_ value: Double, style: ByteCountFormatStyle.Style, locale: Locale) -> String {
        let step: Double = style == .memory ? 1024 : 1000
        var unit = 1.0
        while value / unit >= step { unit *= step }
        let scale = pow(10, Double(decimals(value / unit)))
        return spaced(Int64((value / unit * scale).rounded() / scale * unit).formatted(.byteCount(style: style).locale(locale)))
    }

    // MARK: What each says

    static func health(_ details: BatteryDetails?) -> WidgetReading {
        let isFine = details.map { $0.condition == .normal } ?? true
        return WidgetReading(value: details?.maximumCapacityPercent.map { IslandFormat.percent(Double($0) / 100) } ?? nothing,
                             symbol: isFine ? "heart.fill" : "exclamationmark.triangle.fill",
                             captions: isFine ? ReadingLayout.captions(of: .batteryHealth)
                                 : [String(localized: "Service Recommended"), String(localized: "Service")])
    }

    /// What charges the battery ("+42 W"), or what the Mac draws: from the battery ("−8 W") or the charger.
    static func power(_ state: PowerState, _ details: BatteryDetails?, locale: Locale) -> WidgetReading {
        var reading = WidgetReading(value: nothing, symbol: "bolt.fill", captions: ReadingLayout.captions(of: .batteryPower))
        if state.isCharging, let charge = details?.chargeWatts {
            reading.value = "+" + watts(charge, locale: locale)
        } else if let draw = details?.systemDrawWatts {
            reading.value = (state.isPluggedIn ? "" : "−") + watts(draw, locale: locale)
        } else {
            return reading
        }
        reading.widest = "+" + watts(8.8, locale: locale)
        return reading
    }

    /// The cores' average; the thermometer fuller as it warms.
    static func chip(_ reading: ChipReading?, locale: Locale) -> WidgetReading {
        let captions = ReadingLayout.captions(of: .chipTemperature)
        guard let reading else { return WidgetReading(value: nothing, symbol: "thermometer.medium", captions: captions) }
        let symbol = reading.average < 45 ? "thermometer.low" : reading.average < 75 ? "thermometer.medium" : "thermometer.high"
        // Two figures, as Celsius is nearly always; three in Fahrenheit, which a chip passes a hundred of all the time.
        return WidgetReading(value: temperature(reading.average, locale: locale), widest: temperature(88, locale: locale), symbol: symbol, captions: captions)
    }

    /// The memory in use (as Activity Monitor counts it).
    static func memory(_ used: UInt64?, locale: Locale) -> WidgetReading {
        WidgetReading(value: used.map { bytes(Double($0), style: .memory, locale: locale) } ?? nothing,
                      widest: used == nil ? nil : bytes(8.8 * Double(1 << 30), style: .memory, locale: locale),
                      symbol: "memorychip", captions: ReadingLayout.captions(of: .memory))
    }

    /// It changes slowly: sized for as many figures as it has.
    static func disk(_ free: Int64?, locale: Locale) -> WidgetReading {
        WidgetReading(value: free.map { bytes(Double($0), style: .file, locale: locale) } ?? nothing,
                      widest: free.map { bytes((100e9..<1000e9).contains(Double($0)) ? 888e9 : 8.8e9, style: .file, locale: locale) },
                      symbol: "internaldrive.fill", captions: ReadingLayout.captions(of: .diskSpace))
    }

    /// The startup disk's free space (what Finder calls available). Touches the disk: never on the main thread.
    nonisolated static func freeDiskSpace() -> Int64? {
        try? URL(fileURLWithPath: "/").resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage
    }
}

/// One of the battery's figures: its details, leased only while shown (`BatteryCenter`).
struct BatteryFigureWidget: View {
    let widget: IslandWidget
    let room: WidgetRoom

    @Environment(AppModel.self) private var model
    @Environment(\.locale) private var locale

    var body: some View {
        let battery = model.battery, isPower = widget.kind == .batteryPower
        ReadingWidget(widget: widget, room: room,
                      reading: isPower ? Readouts.power(model.power.state, battery.details, locale: locale) : Readouts.health(battery.details))
            .whileShown { battery.acquire(isPower ? .power : .details) } stop: { battery.release(isPower ? .power : .details) }
    }
}

/// The memory in use, read every two seconds while shown (`SystemStatsMonitor`, shared with the System widget).
struct MemoryWidget: View {
    let widget: IslandWidget
    let room: WidgetRoom

    @Environment(AppModel.self) private var model
    @Environment(\.locale) private var locale

    var body: some View {
        let stats = model.stats
        ReadingWidget(widget: widget, room: room, reading: Readouts.memory(stats.memoryBytes, locale: locale))
            .whileShown { withoutAnimation { stats.startObserving() } } stop: { stats.stopObserving() }
    }
}

/// The startup disk's free space, read as the widget comes on screen (it changes slowly, and nothing watches it).
struct DiskSpaceWidget: View {
    let widget: IslandWidget
    let room: WidgetRoom

    @Environment(\.locale) private var locale
    @State private var free: Int64?

    var body: some View {
        ReadingWidget(widget: widget, room: room, reading: Readouts.disk(free, locale: locale))
            .whileShown {
                Task {
                    let read = await Task.detached(priority: .utility) { Readouts.freeDiskSpace() }.value
                    free = read
                }
            }
    }
}

/// The chip's temperature, read every second while shown (`ThermalMonitor`).
struct ChipTemperatureWidget: View {
    let widget: IslandWidget
    let room: WidgetRoom

    @Environment(AppModel.self) private var model
    @Environment(\.locale) private var locale

    var body: some View {
        let thermals = model.thermals
        ReadingWidget(widget: widget, room: room, reading: Readouts.chip(thermals.chip, locale: locale))
            .whileShown { withoutAnimation { thermals.startObserving() } } stop: { thermals.stopObserving() }
    }
}
