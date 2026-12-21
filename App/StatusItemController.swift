import AppKit
import SwiftUI

/// Owns the AppKit status item independently of the application's lifetime.
/// SwiftUI's menu-bar-only MenuBarExtra can quit the host when removed.
@MainActor
final class StatusItemController: NSObject {
    private let settings: PresentationSettings
    private let openWindow: () -> Void
    private let statusItem: NSStatusItem
    private let popover = NSPopover()
    private var visibilityObservation: NSKeyValueObservation?

    init(settings: PresentationSettings, openWindow: @escaping () -> Void) {
        self.settings = settings
        self.openWindow = openWindow
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        super.init()

        statusItem.behavior = [.removalAllowed]
        statusItem.isVisible = settings.menuBarVisible
        if let button = statusItem.button {
            let image = NSImage(systemSymbolName: "lightbulb.led.fill", accessibilityDescription: "Mi Light")
            image?.isTemplate = true
            button.image = image
            button.toolTip = "Mi Light"
            button.target = self
            button.action = #selector(handleClick(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }

        popover.behavior = .transient
        // Let AppKit provide the native Tahoe glass and opening animation.
        // A nil appearance follows the system's light/dark and material settings.
        popover.appearance = nil
        popover.animates = true
        popover.contentSize = NSSize(width: 440, height: 620)
        popover.contentViewController = NSHostingController(rootView:
            Panel(model: Model.shared, settings: settings, openStandalone: { [weak self] in
                self?.closePopoverAndOpenWindow()
            })
        )
        settings.onVisibilityChanged = { [weak self] visible in
            guard let self else { return }
            if !visible { self.popover.performClose(nil) }
            self.statusItem.isVisible = visible
        }
        visibilityObservation = statusItem.observe(\.isVisible, options: [.new]) { [weak self] _, change in
            guard let visible = change.newValue else { return }
            Task { @MainActor [weak self] in
                guard let self, self.settings.menuBarVisible != visible else { return }
                self.settings.menuBarVisible = visible
            }
        }
    }

    private func closePopoverAndOpenWindow() {
        popover.performClose(nil)
        openWindow()
    }

    @objc private func handleClick(_ sender: NSStatusBarButton) {
        if NSApp.currentEvent?.type == .rightMouseUp {
            showContextMenu(from: sender)
        } else if settings.clickOpensWindow {
            closePopoverAndOpenWindow()
        } else if popover.isShown {
            popover.performClose(nil)
        } else {
            popover.show(relativeTo: sender.bounds, of: sender, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }

    private func showContextMenu(from button: NSStatusBarButton) {
        popover.performClose(nil)
        let menu = NSMenu()
        let open = NSMenuItem(title: "打开独立面板", action: #selector(openFromContext(_:)), keyEquivalent: "")
        open.target = self
        menu.addItem(open)
        let hide = NSMenuItem(title: "隐藏菜单栏图标", action: #selector(hideFromContext(_:)), keyEquivalent: "")
        hide.target = self
        menu.addItem(hide)
        menu.addItem(.separator())
        let quit = NSMenuItem(title: "退出 Mi Light", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
        quit.target = NSApp
        menu.addItem(quit)
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: 0), in: button)
    }

    @objc private func openFromContext(_ sender: Any?) { closePopoverAndOpenWindow() }

    @objc private func hideFromContext(_ sender: Any?) {
        closePopoverAndOpenWindow()
        settings.menuBarVisible = false
    }
}
