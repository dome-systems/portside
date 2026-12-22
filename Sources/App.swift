import AppKit
import SwiftUI

@main
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private let store = PortStore()
    private let alerts = ExposureAlerts()
    private let popover = NSPopover()
    private var statusItem: NSStatusItem!

    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "powerplug", accessibilityDescription: "Portside")
        statusItem.button?.toolTip = "Portside"
        statusItem.button?.target = self
        statusItem.button?.action = #selector(toggle)

        popover.behavior = .transient
        popover.delegate = self
        popover.contentSize = NSSize(width: 480, height: 540)
        popover.contentViewController = NSHostingController(rootView: PortListView(store: store, alerts: alerts))

        alerts.onClick = { [weak self] in self?.show() }
        alerts.start()
        store.onNewExposure = { [weak self] in self?.alerts.post($0) }
        store.startRefreshing(every: 15)
    }

    // Opening the app again (Finder, Spotlight) shows the list, in case the icon is hidden by the notch.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        show()
        return false
    }

    @objc private func toggle() {
        if popover.isShown { popover.performClose(nil) } else { show() }
    }

    private func show() {
        guard !popover.isShown, let button = statusItem.button else { return }
        store.clearPrompts()
        store.startRefreshing(every: 3)
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    func popoverDidClose(_ notification: Notification) { store.startRefreshing(every: 15) }
}
