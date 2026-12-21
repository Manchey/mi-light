import Foundation

struct Device: Codable, Identifiable, Equatable, Sendable {
    var id: String
    var name: String
    var home: String
    var room: String
    var kind: String
    var online: Bool
    var controls: [Control]
    var power: Control? { controls.first { $0.name == "on" || $0.name == "switch-status" } }
    /// A compact native control only has room for one symbol. Prefer
    /// a recognizable fixture or location over the generic category icon.
    var suggestedControlIcon: String {
        guard kind == "light" || kind == "switch" else { return icon }
        let label = name.lowercased()
        func matches(_ words: [String]) -> Bool { words.contains { label.contains($0) } }
        if matches(["屏幕", "挂灯", "screen", "monitor"]) { return "display" }
        if matches(["书桌", "台灯", "阅读灯", "desk", "reading"]) { return "lamp.desk.fill" }
        if matches(["床头", "bedside", "nightstand"]) { return "lamp.table.fill" }
        if matches(["吸顶", "顶灯", "吊灯", "ceiling", "chandelier"]) { return "lamp.ceiling.fill" }
        if matches(["落地", "floor lamp"]) { return "lamp.floor.fill" }
        if matches(["灯带", "strip light", "light strip"]) { return "light.strip.2.fill" }
        if matches(["风扇", "排气", "fan"]) { return "fan.fill" }
        if kind == "switch", matches(["灯", "light"]) {
            let location = (name + " " + room).lowercased()
            if ["客厅", "living"].contains(where: location.contains) { return "sofa.fill" }
            if ["卧室", "bedroom"].contains(where: location.contains) { return "bed.double.fill" }
            if ["厨房", "kitchen"].contains(where: location.contains) { return "fork.knife" }
            if ["浴室", "卫生间", "bathroom"].contains(where: location.contains) { return "bathtub.fill" }
            return "lightbulb.fill"
        }
        return icon
    }
    var icon: String {
        switch kind {
        case "light": "lightbulb.fill"
        case "air-conditioner": "air.conditioner.horizontal.fill"
        case "air-purifier": "air.purifier.fill"
        default: "powerplug.fill"
        }
    }
}

struct Control: Codable, Identifiable, Equatable, Sendable {
    var id: String { "\(siid).\(piid)" }
    var did: String
    var siid: Int
    var piid: Int
    var name: String
    var title: String
    var writable: Bool
    var boolean: Bool?
    var number: Double?
    var range: [Double]?
    var options: [Option]?
    var displayTitle: String {
        let zh = Locale.preferredLanguages.first?.hasPrefix("zh") == true
        return switch name {
        case "brightness": zh ? "亮度" : "Brightness"
        case "color-temperature": zh ? "色温" : "Color temperature"
        case "target-temperature": zh ? "设定温度" : "Target temperature"
        case "mode": zh ? "模式" : "Mode"
        case "fan-level": zh ? "风速" : "Fan speed"
        case "pm2.5-density": "PM2.5"
        case "electric-power": zh ? "功率" : "Power"
        default: title
        }
    }
    func displayValue(_ value: Double) -> String {
        let text = value.formatted(.number.grouping(.never))
        return switch name {
        case "brightness": text + "%"
        case "color-temperature": text + " K"
        case "target-temperature": text + "°C"
        case "pm2.5-density": text + " μg/m³"
        case "electric-power": text + " W"
        default: text
        }
    }
    struct Option: Codable, Hashable, Sendable { var value: Int; var title: String }
}

struct Snapshot: Codable, Sendable {
    var devices: [Device]
    var favorites: [String]
    var updated: Date
    var statusMessage: String? = nil
    // Empty string explicitly selects the automatic device symbol.
    var deviceIcons: [String: String]? = nil

    func deviceIcon(_ device: Device, legacyName: String? = nil, legacyStyle: ControlIconStyle? = nil) -> String {
        if let choice = deviceIcons?[device.id] {
            return ControlIconStyle.resolve(customName: choice, selected: nil, automatic: device.suggestedControlIcon)
        }
        return ControlIconStyle.resolve(customName: legacyName, selected: legacyStyle, automatic: device.suggestedControlIcon)
    }
    var widgetDevices: [Device] {
        let selected = favorites.compactMap { id in devices.first { $0.id == id } }
        return selected.isEmpty ? devices.filter { $0.kind == "light" && $0.power?.writable == true } : selected
    }
    static var url: URL {
        let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.com.milight.shared")
        return (container ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/MiLight")).appendingPathComponent("snapshot.json")
    }
    static func load() -> Snapshot {
        (try? JSONDecoder().decode(Self.self, from: Data(contentsOf: url))) ?? .init(devices: [], favorites: [], updated: .distantPast)
    }
    func save() throws {
        try FileManager.default.createDirectory(at: Self.url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(self).write(to: Self.url, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: Self.url.path)
    }
}
