#if DEBUG
import SwiftUI
import WidgetKit

/// Renders public documentation illustrations from synthetic devices only.
@MainActor
enum DocumentationPreview {
    static func render(to directory: URL) {
        let sample = sampleSnapshot()
        let model = Model(snapshot: sample)
        model.signedIn = true
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        export(Panel(model: model, openStandalone: {}).background(Color(nsColor: .windowBackgroundColor)).environment(\.colorScheme, .light),
               to: directory.appendingPathComponent("menu-panel.png"))
        export(Panel(model: model, standalone: true).frame(width: 950, height: 690).environment(\.colorScheme, .light),
               to: directory.appendingPathComponent("standalone-panel.png"))
        export(Panel(model: model, standalone: true).frame(width: 950, height: 690).environment(\.colorScheme, .dark),
               to: directory.appendingPathComponent("standalone-panel-dark.png"), dark: true)
        if let device = sample.devices.first {
            export(DeviceIconPicker(device: device, current: "lamp.desk.fill", save: { _ in }).background(Color(nsColor: .windowBackgroundColor)).environment(\.colorScheme, .light),
                   to: directory.appendingPathComponent("device-icons.png"))
        }
        export(WidgetContent(family: .systemMedium, snapshot: sample)
            .padding(16).frame(width: 340, height: 158).background(Color(nsColor: .windowBackgroundColor), in: RoundedRectangle(cornerRadius: 18))
            .environment(\.colorScheme, .light),
               to: directory.appendingPathComponent("widget.png"))
        export(WidgetContent(family: .systemSmall, snapshot: sample, selectedIDs: ["demo-lamp"])
            .padding(16).frame(width: 158, height: 158)
            .background(Color(nsColor: .windowBackgroundColor), in: RoundedRectangle(cornerRadius: 18))
            .environment(\.colorScheme, .light),
               to: directory.appendingPathComponent("widget-single.png"))

        // These values are synthetic documentation data, never account history.
        var history = EnvironmentHistory()
        let now = Date()
        for device in sample.devices {
            for control in device.environmentControls {
                guard let number = control.number else { continue }
                history.series[EnvironmentHistory.key(device: device, control: control)] = (0..<145).map { index in
                    let offset = Double(index - 144) * 300
                    let variation = (sin(Double(index) * 0.075) - sin(144 * 0.075)) * (control.environmentMetric == .pm25 ? 4 : 1)
                    return EnvironmentSample(date: now.addingTimeInterval(offset), value: number + variation)
                }
            }
        }
        model.environmentHistory = history
        export(EnvironmentPanel(model: model, devices: sample.devices, query: "", compact: false)
            .frame(width: 760, height: 420).background(Color(nsColor: .windowBackgroundColor)).environment(\.colorScheme, .light),
               to: directory.appendingPathComponent("environment.png"))
        let scene = CustomScene(name: "离家模式", actions: [.init(deviceID: "demo-lamp", on: false), .init(deviceID: "demo-outlet", on: false)])
        export(SceneEditor(snapshot: sample, scene: scene, cancel: {}, save: { _ in true })
            .frame(width: 440, height: 480).background(Color(nsColor: .windowBackgroundColor)).environment(\.colorScheme, .light),
               to: directory.appendingPathComponent("scene-editor.png"))
    }
    /// Repeatedly resize and update a real hosted device panel without cloud writes.
    static func stressLayout() {
        let sample = sampleSnapshot()
        let model = Model(snapshot: sample)
        model.signedIn = true
        let hosting = NSHostingView(rootView: Panel(model: model, standalone: true))
        hosting.sizingOptions = []
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 950, height: 690),
                              styleMask: [.titled, .resizable], backing: .buffered, defer: false)
        window.contentView = hosting
        let started = Date()
        for step in 0..<60 {
            let width = CGFloat(640 + (step % 8) * 100)
            window.setContentSize(NSSize(width: width, height: 480 + CGFloat(step % 4) * 70))
            model.snapshot.updated = Date()
            if let index = model.snapshot.devices.firstIndex(where: { $0.power?.boolean != nil }),
               let power = model.snapshot.devices[index].controls.firstIndex(where: { $0.boolean != nil }) {
                model.snapshot.devices[index].controls[power].boolean?.toggle()
            }
            hosting.layoutSubtreeIfNeeded()
            window.displayIfNeeded()
            RunLoop.current.run(until: Date().addingTimeInterval(0.005))
        }
        print("Layout stress completed: 60 updates in \(Date().timeIntervalSince(started)) seconds")
    }

    private static func export<V: View>(_ view: V, to url: URL, dark: Bool = false) {
        let hosting = NSHostingView(rootView: view)
        let size = hosting.fittingSize
        hosting.frame = NSRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: hosting.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        window.contentView = hosting
        hosting.layoutSubtreeIfNeeded()
        window.displayIfNeeded()
        guard let bitmap = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) else { return }
        hosting.cacheDisplay(in: hosting.bounds, to: bitmap)
        try? bitmap.representation(using: .png, properties: [:])?.write(to: url)
    }
    private static func sampleSnapshot() -> Snapshot {
        func power(_ id: String, _ on: Bool) -> Control {
            .init(did: id, siid: 2, piid: 1, name: "on", title: "Power", writable: true, boolean: on)
        }
        func value(_ id: String, _ piid: Int, _ name: String, _ title: String, _ number: Double, _ range: [Double]) -> Control {
            .init(did: id, siid: 2, piid: piid, name: name, title: title, writable: true, number: number, range: range)
        }
        func choice(_ id: String, _ piid: Int, _ name: String, _ title: String, _ selected: Int, _ options: [Control.Option]) -> Control {
            .init(did: id, siid: 2, piid: piid, name: name, title: title, writable: true, number: Double(selected), options: options)
        }
        let devices: [Device] = [
            .init(id: "demo-lamp", name: "阅读灯", home: "示例家庭", room: "书房", kind: "light", online: true,
                  controls: [power("demo-lamp", true), value("demo-lamp", 2, "brightness", "Brightness", 65, [1, 100, 1]), value("demo-lamp", 3, "color-temperature", "Color temperature", 3500, [2700, 6500, 1])]),
            .init(id: "demo-screen", name: "显示器挂灯", home: "示例家庭", room: "书房", kind: "light", online: true,
                  controls: [power("demo-screen", false), value("demo-screen", 2, "brightness", "Brightness", 70, [1, 100, 1]), value("demo-screen", 3, "color-temperature", "Color temperature", 4000, [2700, 6500, 1])]),
            .init(id: "demo-ac", name: "客厅空调", home: "示例家庭", room: "客厅", kind: "air-conditioner", online: true,
                  controls: [power("demo-ac", true), choice("demo-ac", 3, "mode", "模式", 2, [.init(value: 1, title: "制冷"), .init(value: 2, title: "制热"), .init(value: 3, title: "自动")]), value("demo-ac", 4, "target-temperature", "Temperature", 24, [16, 30, 1])]),
            .init(id: "demo-purifier", name: "净化器", home: "示例家庭", room: "客厅", kind: "air-purifier", online: true, controls: [power("demo-purifier", true), choice("demo-purifier", 3, "mode", "模式", 1, [.init(value: 1, title: "自动"), .init(value: 2, title: "睡眠")]), .init(did: "demo-purifier", siid: 3, piid: 1, name: "pm2.5-density", title: "PM2.5", writable: false, number: 8)]),
            .init(id: "demo-tv", name: "电视", home: "示例家庭", room: "客厅", kind: "television", online: true, controls: [], shutdownAction: .init(did: "demo-tv", siid: 2, aiid: 1)),
            .init(id: "demo-outlet", name: "智能插座", home: "示例家庭", room: "卧室", kind: "outlet", online: true, controls: [power("demo-outlet", false)]),
            .init(id: "demo-bedside", name: "床头阅读灯", home: "示例家庭", room: "卧室", kind: "light", online: true, controls: [power("demo-bedside", false), value("demo-bedside", 2, "brightness", "Brightness", 30, [1, 100, 1])]),
            .init(id: "demo-sensor", name: "温湿度传感器", home: "示例家庭", room: "书房", kind: "environment-sensor", online: true,
                  controls: [.init(did: "demo-sensor", siid: 2, piid: 1, name: "temperature", title: "Temperature", writable: false, number: 23.5),
                             .init(did: "demo-sensor", siid: 2, piid: 2, name: "relative-humidity", title: "Humidity", writable: false, number: 48)])
        ]
        let located = devices.map { device in
            var located = device
            located.roomIdentifier = "demo-home:\(device.room)"
            return located
        }
        return .init(devices: located, favorites: ["demo-lamp", "demo-ac", "demo-outlet", "demo-purifier"], updated: Date())
    }
}
#endif
