import Foundation

/// What a widget shows. What is known about a kind is its `WidgetKindSpec` (`WidgetSpecs`).
nonisolated enum IslandWidgetKind: String, Sendable, CaseIterable, Identifiable {
    /// Artwork, titles, progress and playback buttons.
    case nowPlaying
    /// A ruler to set by scrolling, and its buttons.
    case timer
    case stopwatch
    /// Processor, graphics and memory load.
    case systemStats
    /// The charge and the time left.
    case battery
    // One figure each, with its caption and its symbol (`ReadingWidget`).
    case batteryHealth, batteryPower, diskSpace, memory, chipTemperature

    var id: String { rawValue }

    /// Drawn as a readout (`ReadingWidget`): a value, its caption and its symbol.
    var isReadout: Bool {
        switch self {
        case .batteryHealth, .batteryPower, .diskSpace, .memory, .chipTemperature: true
        default: false
        }
    }

    var spec: WidgetKindSpec { WidgetSpecs.table[self]! }
    var title: String { spec.title }
    var systemImage: String { spec.symbol }
}
