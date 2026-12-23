import SwiftUI
import MijiaCore
#if DEBUG
import WidgetKit
#endif

@MainActor
final class LaunchDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSToolbarDelegate, NSToolbarItemValidation, NSSearchFieldDelegate {
    private var window: NSWindow?
    private var searchToolbarItem: NSSearchToolbarItem?
    private let refreshItemID = NSToolbarItem.Identifier("MiLight.refresh")
    private let searchItemID = NSToolbarItem.Identifier("MiLight.search")
    private var statusItemController: StatusItemController?
    private let settings = PresentationSettings.shared
    private let powerServer = PowerCommandServer()
    private let watchdog = HangWatchdog()

    func showPanel() {
        statusItemController?.closeMenu()
        if window == nil {
            let panel = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 950, height: 690),
                                 styleMask: [.titled, .closable, .miniaturizable, .resizable],
                                 backing: .buffered, defer: false)
            panel.title = "Mi Light"
            let toolbar = NSToolbar(identifier: "MiLight.MainToolbar")
            toolbar.delegate = self
            toolbar.displayMode = .iconOnly
            toolbar.allowsUserCustomization = false
            panel.toolbar = toolbar
            panel.toolbarStyle = .unified
            let hosting = NSHostingView(rootView: Panel(model: Model.shared, settings: settings, standalone: true))
            // AppKit owns the window dimensions. Avoid hosting-view intrinsic-size
            // feedback during live resize of the scrolling device panel.
            hosting.sizingOptions = []
            hosting.frame = panel.contentRect(forFrameRect: panel.frame)
            panel.contentView = hosting
            panel.contentMinSize = NSSize(width: 640, height: 480)
            panel.isReleasedWhenClosed = false
            panel.delegate = self
            panel.center()
            _ = panel.setFrameUsingName("MiLight.MainWindow.Sidebar")
            panel.setFrameAutosaveName("MiLight.MainWindow.Sidebar")
            window = panel
        }
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        Diagnostics.event("window.opened")
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.flexibleSpace, refreshItemID, searchItemID]
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.flexibleSpace, refreshItemID, searchItemID]
    }

    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier identifier: NSToolbarItem.Identifier,
                 willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        if identifier == searchItemID {
            let item = NSSearchToolbarItem(itemIdentifier: identifier)
            let field = NSSearchField()
            field.placeholderString = "搜索设备或场景"
            field.stringValue = settings.windowSearch
            field.sendsSearchStringImmediately = true
            field.sendsWholeSearchString = false
            field.delegate = self
            field.target = self
            field.action = #selector(searchChanged(_:))
            item.searchField = field
            item.preferredWidthForSearchField = 240
            item.label = "搜索"
            searchToolbarItem = item
            return item
        }
        if identifier == refreshItemID {
            let item = NSToolbarItem(itemIdentifier: identifier)
            item.label = "刷新"
            item.toolTip = "同步家庭、房间和设备状态"
            item.image = NSImage(systemSymbolName: "arrow.clockwise", accessibilityDescription: "刷新")
            item.target = self
            item.action = #selector(refreshDevices(_:))
            return item
        }
        return nil
    }

    func validateToolbarItem(_ item: NSToolbarItem) -> Bool {
        if item.itemIdentifier == refreshItemID {
            let model = Model.shared
            return model.signedIn && !model.busy && model.deviceOperations.isEmpty && model.runningScene == nil
        }
        return true
    }

    func controlTextDidChange(_ notification: Notification) {
        guard let field = notification.object as? NSSearchField else { return }
        searchChanged(field)
    }

    func controlTextDidBeginEditing(_ notification: Notification) {
        settings.windowCommand = .search
    }

    @objc private func searchChanged(_ field: NSSearchField) {
        settings.windowSearch = field.stringValue
    }

    @objc private func refreshDevices(_ sender: Any?) {
        Task { await Model.shared.sync() }
    }

    func windowWillClose(_ notification: Notification) {
        guard let closing = notification.object as? NSWindow, closing === window else { return }
        closing.saveFrame(usingName: "MiLight.MainWindow.Sidebar")
        closing.contentView = nil
        window = nil
        searchToolbarItem = nil
        Diagnostics.event("window.closed")
        NSApp.setActivationPolicy(.accessory)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showPanel()
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationWillTerminate(_ notification: Notification) {
        powerServer.stop()
        watchdog.stop()
        Diagnostics.event("app.terminated")
    }

    private func installApplicationMenu() {
        let menu = NSMenu()
        let appItem = NSMenuItem()
        menu.addItem(appItem)
        let appMenu = NSMenu(title: "Mi Light")
        let panel = NSMenuItem(title: "打开独立面板", action: #selector(openFromMenu(_:)), keyEquivalent: "0")
        panel.target = self
        appMenu.addItem(panel)
        let preferences = NSMenuItem(title: "设置…", action: #selector(openSettings(_:)), keyEquivalent: ",")
        preferences.target = self
        appMenu.addItem(preferences)
        appMenu.addItem(.separator())
        let quit = NSMenuItem(title: "退出 Mi Light", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        quit.target = NSApp
        appMenu.addItem(quit)
        appItem.submenu = appMenu
        // Retain standard editing shortcuts for the device search field.
        let editItem = NSMenuItem()
        let editMenu = NSMenu(title: "编辑")
        for (title, action, key) in [("剪切", #selector(NSText.cut(_:)), "x"),
                                    ("拷贝", #selector(NSText.copy(_:)), "c"),
                                    ("粘贴", #selector(NSText.paste(_:)), "v"),
                                    ("全选", #selector(NSText.selectAll(_:)), "a")] {
            editMenu.addItem(withTitle: title, action: action, keyEquivalent: key)
        }
        editMenu.addItem(.separator())
        let search = NSMenuItem(title: "搜索设备", action: #selector(searchDevices(_:)), keyEquivalent: "f")
        search.target = self
        editMenu.addItem(search)
        editItem.submenu = editMenu
        menu.addItem(editItem)
        let windowItem = NSMenuItem()
        let windowMenu = NSMenu(title: "窗口")
        windowMenu.addItem(withTitle: "关闭窗口", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowMenu.addItem(withTitle: "最小化", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowItem.submenu = windowMenu
        menu.addItem(windowItem)
        NSApp.windowsMenu = windowMenu
        NSApp.mainMenu = menu
    }

    @objc private func openFromMenu(_ sender: Any?) { showPanel() }

    @objc private func openSettings(_ sender: Any?) {
        settings.windowCommand = .settings
        showPanel()
    }

    @objc private func searchDevices(_ sender: Any?) {
        settings.windowCommand = .search
        showPanel()
        searchToolbarItem?.beginSearchInteraction()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        #if DEBUG
        if CommandLine.arguments.contains("--verify-diagnostics") {
            watchdog.start()
            Diagnostics.event("diagnostics.self_test.start")
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                Thread.sleep(forTimeInterval: 11)
                DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
                    Diagnostics.event("diagnostics.self_test.complete")
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1) { NSApp.terminate(nil) }
                }
            }
            return
        }
        if CommandLine.arguments.contains("--layout-stress") {
            DocumentationPreview.stressLayout()
            NSApp.terminate(nil)
            return
        }
        if CommandLine.arguments.contains("--widget-status") {
            Task {
                do {
                    let configurations: [WidgetInfo] = try await withCheckedThrowingContinuation { continuation in
                        WidgetCenter.shared.getCurrentConfigurations { continuation.resume(with: $0) }
                    }
                    let count = configurations.filter { $0.kind == "MiLightWidget" || $0.kind == "MiLightSelectedWidget" }.count
                    print("Mi Light widget configurations: \(count)")
                    if #available(macOS 26.0, *) {
                        let controls = try await ControlCenter.shared.currentControls()
                        print("Mi Light control configurations: \(controls.filter { $0.kind == "MiLight.DevicePower" }.count)")
                    }
                } catch {
                    print("Widget status unavailable: \(error.localizedDescription)")
                }
                NSApp.terminate(nil)
            }
            return
        }
        if let index = CommandLine.arguments.firstIndex(of: "--render-documentation"), CommandLine.arguments.indices.contains(index + 1) {
            DocumentationPreview.render(to: URL(fileURLWithPath: CommandLine.arguments[index + 1]))
            NSApp.terminate(nil)
            return
        }
        #endif
        Diagnostics.event("app.launched", ["version": Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown",
                                           "system": ProcessInfo.processInfo.operatingSystemVersionString])
        watchdog.start()
        installApplicationMenu()
        statusItemController = StatusItemController(settings: settings) { [weak self] in self?.showPanel() }
        powerServer.start()
        Task { await Model.shared.start() }
        let backgroundLaunch = CommandLine.arguments.contains("--background-control")
        if CommandLine.arguments.contains("--show-panel") || !backgroundLaunch { showPanel() }
        Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60))
                await Model.shared.refreshPeriodically()
            }
        }
    }
}

@main
@MainActor
enum MiLightApp {
    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let delegate = LaunchDelegate()
        app.delegate = delegate
        app.run()
        withExtendedLifetime(delegate) {}
    }
}
