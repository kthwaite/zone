import SwiftUI

@main
struct ZoneApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    var body: some Scene {
        // SwiftUI requires a scene. The interface is the menu bar item that the delegate creates.
        Settings { EmptyView() }
            .commands { CommandGroup(replacing: .appSettings) {} }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let monitor = Monitor()
    private var statusItem: StatusItemController?
    private var activity: (any NSObjectProtocol)?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Without this, macOS slows the timers of an app that has no windows, leaving holes in the charts.
        activity = ProcessInfo.processInfo.beginActivity(
            options: .userInitiatedAllowingIdleSystemSleep, reason: "Recording system usage"
        )
        monitor.start()
        statusItem = StatusItemController(monitor: monitor)
    }
    /// Opening Zone again shows the popover, which helps when a full menu bar hides the item.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        statusItem?.openPopover()
        return false
    }
}
