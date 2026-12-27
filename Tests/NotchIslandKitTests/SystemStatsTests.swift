import Foundation
import Testing
@testable import NotchIslandKit

/// System: the graphics processor's share, which layout a size gets (lines, rings, the graph with
/// dials), the dials' texts, the graph's drawing, and widgets saved before the graph.
@MainActor @Suite struct SystemStatsTests {


    @Test func graphicsShareFromTheAcceleratorsStatistics() {
        #expect(GPUStats.utilization(in: ["Device Utilization %": 35, "Renderer Utilization %": 20]) == 0.35)
        // The renderer's where the device's is missing; held within 0…1.
        #expect(GPUStats.utilization(in: ["Renderer Utilization %": 20]) == 0.2)
        #expect(GPUStats.utilization(in: ["Device Utilization %": 140]) == 1)
        #expect(GPUStats.utilization(in: ["Alloc system memory": 2_120_646_656]) == nil)
    }

    @Test func theDialsTexts() {
        #expect(SystemStatsWidget.percentNumber(0.234) == "23")
        #expect(SystemStatsWidget.percentNumber(1.4) == "100")
        // Gigabytes as Activity Monitor counts them, two decimals in the locale's way.
        let bytes = UInt64(16.12 * 1_073_741_824)
        #expect(SystemStatsWidget.gigabytes(bytes, locale: Locale(identifier: "en_US")) == "16.12")
        #expect(SystemStatsWidget.gigabytes(bytes, locale: Locale(identifier: "hu_HU")) == "16,12")
        #expect(SystemStatsWidget.memoryWord(physical: 17_179_869_184).contains("16"))
        #expect(!SystemStatsWidget.memoryWord(physical: 17_179_869_184, short: true).contains("GB"))
        #expect(SystemStatsWidget.word(0.05) != SystemStatsWidget.word(0.9))
    }

}
