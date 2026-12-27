import AppKit
import SwiftUI

/// The island is an AppKit panel and the menu bar icon is a status item.
/// SwiftUI supplies an inert scene, not an app Settings window.
public struct NotchIslandApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    public init() {}

    public var body: some Scene {
        // SwiftUI requires a scene; this inert scene has no Settings command or content.
        SwiftUI.Settings { EmptyView() }
            .commands { CommandGroup(replacing: .appSettings) {} }
    }
}
