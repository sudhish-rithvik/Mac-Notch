import SwiftUI

nonisolated enum WidgetMetrics {
    /// Inside a widget's plate.
    static let padding: CGFloat = 6
    /// Concentric with the round buttons and icons in a widget's corners (about 28 points, inside
    /// its 6-point padding: 6 + 14).
    static let cornerRadius: CGFloat = 20
    /// Below this inner height a widget draws a single row, with small controls.
    static let singleRowHeight: CGFloat = 44
}
