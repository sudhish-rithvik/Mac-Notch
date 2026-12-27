import SwiftUI

/// Processor, graphics and memory load, a dial for each: the first two in percent, memory's in gigabytes. Sampled only
/// while the widget is shown (`SystemStatsMonitor`).
struct SystemStatsWidget: View {
    let widget: IslandWidget
    let room: WidgetRoom

    @Environment(AppModel.self) private var model

    /// A load's name in its dial.
    nonisolated static func title(_ load: ElementID) -> String {
        switch load {
        case .gpuLoad: "GPU"
        case .memoryLoad: "RAM"
        default: "CPU"
        }
    }

    var body: some View {
        // No animation on the readings: an ease to every two-second sample kept the open panel
        // redrawing ~50 frames out of every 100 (measured, ~5% CPU). A step is one frame.
        WidgetCanvas(widget: widget, room: room) { LoadDial(load: $0.id, diameter: DialRow.diameter(in: $0.frame.size)) }
            .whileShown { withoutAnimation { model.stats.startObserving(.gpu) } } stop: { model.stats.stopObserving(.gpu) }
    }

    // MARK: Texts

    /// "23": a load in whole percent.
    static func percentNumber(_ fraction: Double) -> String { "\(Int((min(max(fraction, 0), 1) * 100).rounded()))" }

    /// "16.12": gigabytes (as Activity Monitor counts them) to two decimals, in the locale's way.
    static func gigabytes(_ bytes: UInt64, digits: Int = 2, locale: Locale = .current) -> String {
        (Double(bytes) / 1_073_741_824).formatted(.number.precision(.fractionLength(digits)).locale(locale))
    }

    /// A load's word over its dial: idle, light, busy, heavy.
    static func word(_ fraction: Double) -> String {
        fraction < 0.1 ? String(localized: "Idle") : fraction < 0.6 ? String(localized: "Light")
            : fraction < 0.85 ? String(localized: "Busy") : String(localized: "Heavy")
    }

    /// Under memory's value: of how much there is ("of 16 GB"; `short`: without the unit).
    static func memoryWord(physical: UInt64, short: Bool = false) -> String {
        let gigabytes = Int((Double(physical) / 1_073_741_824).rounded())
        return short ? String(localized: "of \(gigabytes)") : String(localized: "of \(gigabytes) GB")
    }

    /// Over memory's value: the swap in use ("2.41 GB swap") whenever there is any, else — memory
    /// short with nothing swapped yet — that it is under pressure; nil while neither.
    static func memoryDetail(swap: UInt64?, pressure: MemoryPressure, locale: Locale = .current) -> String? {
        if let swap, swap > 0 { return String(localized: "\(gigabytes(swap, locale: locale)) GB swap") }
        return pressure == .normal ? nil : String(localized: "Memory pressure")
    }

    /// It said shorter, where the whole does not fit over the value: "2.4 GB swap", "Pressure".
    static func memoryDetailShort(swap: UInt64?, pressure: MemoryPressure, locale: Locale = .current) -> [String] {
        guard let swap, swap > 0 else { return pressure == .normal ? [] : [String(localized: "Pressure")] }
        let gigabytes = gigabytes(swap, digits: 1, locale: locale)
        return [String(localized: "\(gigabytes) GB swap"), String(localized: "\(gigabytes) GB")]
    }

    /// The swap line's colour: macOS's own for the pressure (Activity Monitor's graph) — yellow at
    /// its warning, red when memory has run out; nil (the dial's dim ink) while it is normal.
    static func memoryDetailColor(_ pressure: MemoryPressure) -> Color? {
        switch pressure {
        case .normal: nil
        case .warning: Color(red: 1, green: 0.82, blue: 0.25)
        case .critical: Color(red: 1, green: 0.3, blue: 0.25)
        }
    }
}

/// One load as a dial: the processor's and the graphics processor's in percent under their word, memory's in gigabytes over
/// how much there is ("of 16 GB") and under what is swapped; each in its own colour. In a view of its own: a reading goes
/// over the loads it changed, not the whole widget.
private struct LoadDial: View {
    let load: ElementID
    let diameter: CGFloat

    @Environment(AppModel.self) private var model
    @Environment(\.locale) private var locale

    private static let cpuTint = Color(red: 0.35, green: 0.72, blue: 1)
    private static let gpuTint = Color(red: 0.76, green: 0.52, blue: 1)
    private static let memoryTint = Color(red: 1, green: 0.62, blue: 0.28)

    var body: some View {
        let stats = model.stats, name = SystemStatsWidget.title(load)
        let most = SystemStatsWidget.gigabytes(stats.physicalMemory, locale: locale)
        // Memory's value is the widest the dials have: the others are as large, so all stand on one line.
        let size = DialReading(number: most).points(inDial: diameter)
        if load == .memoryLoad {
            let used = stats.memoryBytes.map { SystemStatsWidget.gigabytes($0, locale: locale) }
            let swapped = SystemStatsWidget.memoryDetail(swap: stats.swapBytes, pressure: stats.memoryPressure, locale: locale)
            ReadingDial(fraction: used == nil ? nil : stats.memory, diameter: diameter, reading: used.map { DialReading(number: $0, widest: most) },
                        word: swapped.map {
                            DialWord(text: $0, shorter: SystemStatsWidget.memoryDetailShort(swap: stats.swapBytes, pressure: stats.memoryPressure, locale: locale),
                                     tint: SystemStatsWidget.memoryDetailColor(stats.memoryPressure))
                        },
                        name: name,
                        detail: DialWord(text: SystemStatsWidget.memoryWord(physical: stats.physicalMemory),
                                         shorter: [SystemStatsWidget.memoryWord(physical: stats.physicalMemory, short: true)]),
                        valueSize: size, tint: Self.memoryTint,
                        accessibilityLabel: "\(name) \(used ?? "—") GB" + (swapped.map { ", \($0)" } ?? ""))
        } else {
            let fraction = load == .gpuLoad ? stats.gpu : stats.cpu, percent = fraction.map(SystemStatsWidget.percentNumber)
            ReadingDial(fraction: fraction, diameter: diameter, reading: percent.map { DialReading(number: $0, unit: "%", widest: "100") },
                        word: fraction.map { DialWord(text: SystemStatsWidget.word($0)) }, name: name, valueSize: size,
                        tint: load == .gpuLoad ? Self.gpuTint : Self.cpuTint, accessibilityLabel: "\(name) \(percent ?? "—") %")
        }
    }
}
