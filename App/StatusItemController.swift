import AppKit
import SwiftUI
import Observation

/// Owns the AppKit status item independently of the application's lifetime.
/// SwiftUI's menu-bar-only MenuBarExtra can quit the host when removed.
@MainActor
final class StatusItemController: NSObject, NSPopoverDelegate {
    private let settings: PresentationSettings
    private let openWindow: () -> Void
    private let statusItem: NSStatusItem
    private let popover = NSPopover()
    private var glassPanel: NSPanel?
    private var outsideClickMonitor: Any?
    private var localClickMonitor: Any?
    private var lastIconState: (colored: Bool, active: Bool)?
    private var visibilityObservation: NSKeyValueObservation?

    init(settings: PresentationSettings, openWindow: @escaping () -> Void) {
        self.settings = settings
        self.openWindow = openWindow
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        super.init()

        statusItem.behavior = [.removalAllowed]
        statusItem.isVisible = settings.menuBarVisible
        if let button = statusItem.button {
            button.toolTip = "Mi Light"
            button.target = self
            button.action = #selector(handleClick(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }

        observeIconState()
        popover.behavior = .transient
        popover.animates = true
        popover.contentSize = NSSize(width: 440, height: 620)
        popover.delegate = self
        settings.onVisibilityChanged = { [weak self] visible in
            guard let self else { return }
            if !visible { self.closeMenu() }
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

    private func observeIconState() {
        let state = withObservationTracking {
            let model = Model.shared
            return (colored: settings.coloredMenuBarIcon,
                    active: model.signedIn && model.snapshot.devices.contains {
                        $0.online && $0.power?.boolean == true
                    })
        } onChange: { [weak self] in
            Task { @MainActor in self?.observeIconState() }
        }
        let active = state.colored && state.active
        guard lastIconState?.colored != state.colored || lastIconState?.active != active else { return }
        lastIconState = (state.colored, active)
        statusItem.button?.image = Self.makeStatusIcon(colored: state.colored, active: active)
    }

    static func makeStatusIcon(colored: Bool, active: Bool) -> NSImage {
        let image = NSImage(size: NSSize(width: 21, height: 17), flipped: true) { rect in
            let charcoal = NSColor(srgbRed: 36/255, green: 34/255, blue: 32/255, alpha: 1)
            let orange = NSColor(srgbRed: 1, green: 121/255, blue: 0, alpha: 1)
            func point(_ x: CGFloat, _ y: CGFloat) -> NSPoint {
                NSPoint(x: rect.minX + x * rect.width / 100, y: rect.minY + y * rect.height / 100)
            }

            let lower = NSBezierPath()
            lower.move(to: point(72, 48))
            lower.curve(to: point(8, 74), controlPoint1: point(39, 47), controlPoint2: point(8, 51))
            lower.line(to: point(8, 85))
            lower.curve(to: point(17, 91), controlPoint1: point(8, 90), controlPoint2: point(12, 92))
            lower.curve(to: point(43, 70), controlPoint1: point(27, 90), controlPoint2: point(36, 80))
            lower.curve(to: point(72, 48), controlPoint1: point(51, 58), controlPoint2: point(61, 55))
            lower.close()
            (colored ? charcoal : NSColor.black).setFill()
            lower.fill()

            let upper = NSBezierPath()
            upper.move(to: point(46, 50))
            upper.curve(to: point(86, 9), controlPoint1: point(53, 28), controlPoint2: point(70, 13))
            upper.curve(to: point(94, 16), controlPoint1: point(91, 8), controlPoint2: point(94, 11))
            upper.line(to: point(94, 36))
            upper.curve(to: point(81, 47), controlPoint1: point(94, 43), controlPoint2: point(88, 46))
            upper.curve(to: point(46, 50), controlPoint1: point(69, 50), controlPoint2: point(55, 49))
            upper.close()
            (colored && active ? orange : colored ? charcoal : NSColor.black).setFill()
            upper.fill()
            return true
        }
        image.isTemplate = !colored
        image.accessibilityDescription = "Mi Light"
        return image
    }

    private func makeContent() -> Panel {
        Panel(model: Model.shared, settings: settings, openStandalone: { [weak self] in
            self?.closePopoverAndOpenWindow()
        })
    }

    @available(macOS 26.0, *)
    private func makeGlassPanel() -> NSPanel {
        let panel = GlassMenuPanel(contentRect: NSRect(x: 0, y: 0, width: 440, height: 620),
                                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .popUpMenu
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        let glass = NSGlassEffectView(frame: panel.contentLayoutRect)
        glass.style = .regular
        glass.cornerRadius = 28
        let hosting = NSHostingView(rootView: makeContent())
        hosting.sizingOptions = []
        hosting.frame = glass.bounds
        hosting.autoresizingMask = [.width, .height]
        glass.contentView = hosting
        panel.contentView = glass
        panel.onDismiss = { [weak self] in self?.closeMenu() }
        return panel
    }

    func popoverDidClose(_ notification: Notification) {
        popover.contentViewController = nil
        Diagnostics.event("menu.closed")
    }

    private func closePopoverAndOpenWindow() {
        closeMenu()
        openWindow()
    }

    @objc private func handleClick(_ sender: NSStatusBarButton) {
        if NSApp.currentEvent?.type == .rightMouseUp {
            showContextMenu(from: sender)
        } else if settings.clickOpensWindow {
            closePopoverAndOpenWindow()
        } else if glassPanel?.isVisible == true || popover.isShown {
            closeMenu()
        } else if #available(macOS 26.0, *) {
            let panel = makeGlassPanel()
            glassPanel = panel
            showGlassPanel(panel, from: sender)
        } else {
            popover.contentViewController = NSHostingController(rootView: makeContent())
            Diagnostics.event("menu.opened")
            popover.show(relativeTo: sender.bounds, of: sender, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }

    private func showGlassPanel(_ panel: NSPanel, from button: NSStatusBarButton) {
        guard let buttonWindow = button.window, let screen = buttonWindow.screen else { closeMenu(); return }
        Diagnostics.event("menu.opened")
        let anchor = buttonWindow.convertToScreen(button.convert(button.bounds, to: nil))
        let bounds = screen.visibleFrame
        let size = panel.frame.size
        let x = min(max(anchor.midX - size.width / 2, bounds.minX + 8), bounds.maxX - size.width - 8)
        let y = max(bounds.minY + 8, min(anchor.minY, bounds.maxY) - size.height - 6)
        panel.setFrameOrigin(NSPoint(x: x, y: y))
        panel.makeKeyAndOrderFront(nil)
        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor in self?.closeMenu() }
        }
        localClickMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            if let window = event.window, window !== panel, window.level == .normal, window.sheetParent == nil {
                self?.closeMenu()
            }
            return event
        }
    }

    func closeMenu() {
        if let outsideClickMonitor { NSEvent.removeMonitor(outsideClickMonitor) }
        if let localClickMonitor { NSEvent.removeMonitor(localClickMonitor) }
        outsideClickMonitor = nil
        localClickMonitor = nil
        if let panel = glassPanel {
            panel.orderOut(nil)
            panel.contentView = nil
            glassPanel = nil
            Diagnostics.event("menu.closed")
        }
        if popover.isShown { popover.performClose(nil) }
    }

    private func showContextMenu(from button: NSStatusBarButton) {
        closeMenu()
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

@available(macOS 26.0, *)
private final class GlassMenuPanel: NSPanel {
    var onDismiss: (() -> Void)?
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    override func cancelOperation(_ sender: Any?) { onDismiss?() }
}
