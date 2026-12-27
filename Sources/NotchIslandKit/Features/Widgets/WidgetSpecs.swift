import Foundation

/// Every kind of widget, as data (`WidgetKindSpec`).
nonisolated enum WidgetSpecs {
    static let table: [IslandWidgetKind: WidgetKindSpec] = [
        .nowPlaying: WidgetKindSpec(
            title: "Now Playing", symbol: "play.circle.fill",
            order: [.artwork, .trackInfo, .artist, .progress, .previousButton, .playbackButtons, .nextButton],
            standardLooks: [.previousButton: .sideGlass, .nextButton: .sideGlass]
        ),
        .timer: WidgetKindSpec(
            title: "Timer", symbol: "timer",
            order: [.ruler, .readout, .timerActions, .timerCancel],
            required: [.timerActions],
            standardLooks: [.timerActions: .wideGlass]
        ),
        .stopwatch: WidgetKindSpec(
            title: "Stopwatch", symbol: "stopwatch.fill",
            order: [.readout, .resetButton, .stopwatchButton],
            required: [.stopwatchButton],
            standardLooks: [.stopwatchButton: .wideGlass]
        ),
        .systemStats: WidgetKindSpec(
            title: "System", symbol: "cpu.fill",
            order: [.cpuLoad, .gpuLoad, .memoryLoad]
        ),
        .battery: WidgetKindSpec(
            title: "Battery", symbol: "battery.75percent",
            order: [.batteryGlyph, .timeRemaining]
        ),
        .batteryHealth: readout("Battery Health", "heart.fill"),
        .batteryPower: readout("Power", "bolt.fill"),
        .diskSpace: readout("Disk Space", "internaldrive.fill"),
        .memory: readout("Memory", "memorychip"),
        .chipTemperature: readout("Chip Temperature", "thermometer.medium"),
    ]

    /// A readout's parts: the value, the caption and the symbol.
    private static func readout(_ title: String, _ symbol: String) -> WidgetKindSpec {
        WidgetKindSpec(title: title, symbol: symbol, order: [.symbol, .value, .label], required: [.value],
                       standardLooks: [.symbol: .plain])
    }
}
