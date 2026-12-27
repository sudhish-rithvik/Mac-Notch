import AppKit

/// The app's persistent menu-bar icon, with `MenuBarMenu` under it. It remains available
/// while the app runs, so the user always has a way to quit without a Settings page.
///
/// An AppKit status item, not SwiftUI's `MenuBarExtra`: that one updates the whole app whenever its
/// button's appearance is set, and macOS sets it, twice, for the copies on the other Spaces each time
/// the app comes forward or goes back. Nothing about the icon had changed, and it was ~30 ms on the
/// main thread in the middle of every opening and closing of Siri and of Settings (measured); this one
/// takes none.
final class MenuBarItem {
    private let item: NSStatusItem
    private let menu: MenuBarMenu

    init(model: AppModel) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.behavior = []
        item.isVisible = true
        item.button?.image = NSImage(systemSymbolName: Self.symbol, accessibilityDescription: "Mac-Notch")
        item.button?.setAccessibilityTitle("Mac-Notch")
        item.button?.toolTip = "Mac-Notch"
        let menu = MenuBarMenu(model: model)
        item.menu = menu.menu
        self.menu = menu
        self.item = item
    }

    /// A pill hugging the top edge — the island itself. Resolved once with a fallback because SF
    /// Symbol availability follows the OS, not the SDK the app was built with.
    private static let symbol: String = {
        let preferred = "capsule.tophalf.filled"
        let fallback = "rectangle.topthird.inset.filled"
        return NSImage(systemSymbolName: preferred, accessibilityDescription: nil) != nil ? preferred : fallback
    }()
}
