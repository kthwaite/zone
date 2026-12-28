import SwiftUI
import ZoneCore

/// Owns the menu bar item and the popover it opens.
final class StatusItemController: NSObject, NSPopoverDelegate {
    private let monitor: Monitor
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let popover = NSPopover()
    private var shownLevels: MenuBarLevels?
    private var closeTime = Date.distantPast

    init(monitor: Monitor) {
        self.monitor = monitor
        super.init()
        item.autosaveName = "Zone"
        item.button?.setAccessibilityLabel("Zone")
        item.button?.target = self
        item.button?.action = #selector(togglePopover)
        item.button?.sendAction(on: .leftMouseDown)
        popover.behavior = .transient
        popover.delegate = self

        Task { [weak self] in
            for await levels in Observations({ MenuBarLevels(monitor.reading) }) {
                self?.show(levels)
            }
        }
    }

    private func show(_ levels: MenuBarLevels) {
        if levels.looksDifferent(from: shownLevels) { item.button?.image = levels.image }
        shownLevels = levels
        item.button?.toolTip = levels.summary
        item.button?.setAccessibilityValue(levels.summary)
    }

    @objc private func togglePopover() {
        if popover.isShown {
            popover.performClose(nil)
        } else if Date.now.timeIntervalSince(closeTime) > 0.2 {
            // Otherwise this same click has just closed the popover, as any click outside it does.
            openPopover()
        }
    }

    func openPopover() {
        guard let button = item.button, !popover.isShown else { return }
        // The view exists only while the popover is open, so a closed popover costs nothing to update.
        let content = NSHostingController(rootView: PopoverView(monitor: monitor))
        content.sizingOptions = .preferredContentSize
        popover.contentViewController = content
        monitor.isVisible = true
        NSApp.activate()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        content.view.window?.makeKey()
    }

    func popoverWillClose(_ notification: Notification) {
        closeTime = .now
    }

    func popoverDidClose(_ notification: Notification) {
        monitor.isVisible = false
        popover.contentViewController = nil
    }
}
