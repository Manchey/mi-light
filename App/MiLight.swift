import SwiftUI
import MijiaCore
#if DEBUG
import WidgetKit
#endif

@MainActor
final class LaunchDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var window: NSWindow?
    private var statusItemController: StatusItemController?
    private let settings = PresentationSettings.shared
    private let powerServer = PowerCommandServer()

    func showPanel() {
        if window == nil {
            let panel = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 950, height: 690),
                                 styleMask: [.titled, .closable, .miniaturizable, .resizable],
                                 backing: .buffered, defer: false)
            panel.title = "Mi Light"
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
    }

    func windowWillClose(_ notification: Notification) {
        guard notification.object as? NSWindow === window else { return }
        NSApp.setActivationPolicy(.accessory)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showPanel()
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationWillTerminate(_ notification: Notification) {
        powerServer.stop()
    }

    private func installApplicationMenu() {
        let menu = NSMenu()
        let appItem = NSMenuItem()
        menu.addItem(appItem)
        let appMenu = NSMenu(title: "Mi Light")
        let panel = NSMenuItem(title: "打开独立面板", action: #selector(openFromMenu(_:)), keyEquivalent: "0")
        panel.target = self
        appMenu.addItem(panel)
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

    func applicationDidFinishLaunching(_ notification: Notification) {
        #if DEBUG
        if CommandLine.arguments.contains("--widget-status") {
            Task {
                do {
                    let configurations: [WidgetInfo] = try await withCheckedThrowingContinuation { continuation in
                        WidgetCenter.shared.getCurrentConfigurations { continuation.resume(with: $0) }
                    }
                    let count = configurations.filter { $0.kind == "MiLightWidget" }.count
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
        installApplicationMenu()
        statusItemController = StatusItemController(settings: settings) { [weak self] in self?.showPanel() }
        powerServer.start()
        Task { await Model.shared.start() }
        let backgroundLaunch = CommandLine.arguments.contains("--background-control")
        if CommandLine.arguments.contains("--show-panel") || !backgroundLaunch { showPanel() }
        Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60))
                await Model.shared.refresh()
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
