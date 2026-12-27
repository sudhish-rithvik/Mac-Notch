import Foundation

/// One element of a widget (its title, a button, its ruler…), by name.
nonisolated struct ElementID: RawRepresentable, Hashable, Sendable, Identifiable {
    let rawValue: String

    init(rawValue: String) { self.rawValue = rawValue }

    var id: String { rawValue }

    static let readout = ElementID(rawValue: "readout")
    static let resetButton = ElementID(rawValue: "resetButton")
    static let stopwatchButton = ElementID(rawValue: "stopwatchButton")
    static let artwork = ElementID(rawValue: "artwork")
    static let trackInfo = ElementID(rawValue: "trackInfo")
    static let artist = ElementID(rawValue: "artist")
    static let progress = ElementID(rawValue: "progress")
    static let elapsedTime = ElementID(rawValue: "elapsedTime")
    static let remainingTime = ElementID(rawValue: "remainingTime")
    static let playbackButtons = ElementID(rawValue: "playbackButtons")
    static let skipButtons = ElementID(rawValue: "skipButtons")
    static let previousButton = ElementID(rawValue: "previousButton")
    static let nextButton = ElementID(rawValue: "nextButton")
    static let cpuLoad = ElementID(rawValue: "cpuLoad")
    static let memoryLoad = ElementID(rawValue: "memoryLoad")
    static let gpuLoad = ElementID(rawValue: "gpuLoad")
    static let value = ElementID(rawValue: "value")
    static let label = ElementID(rawValue: "label")
    static let symbol = ElementID(rawValue: "symbol")
    static let batteryGlyph = ElementID(rawValue: "batteryGlyph")
    static let percentage = ElementID(rawValue: "percentage")
    static let timeRemaining = ElementID(rawValue: "timeRemaining")
    static let ruler = ElementID(rawValue: "ruler")
    static let timerActions = ElementID(rawValue: "timerActions")
    static let timerCancel = ElementID(rawValue: "timerActions.cancel")
    static let rulerUnit = ElementID(rawValue: "ruler.unit")
}
