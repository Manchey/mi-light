import Foundation

struct DeviceRoom: Hashable, Sendable {
    var home: String
    var name: String
    var identifier: String?
}

struct DeviceAction: Codable, Equatable, Sendable {
    var did: String
    var siid: Int
    var aiid: Int
}

struct Device: Codable, Identifiable, Equatable, Sendable {
    var id: String
    var name: String
    var home: String
    var room: String
    var kind: String
    var online: Bool
    var controls: [Control]
    var roomIdentifier: String? = nil
    var shutdownAction: DeviceAction? = nil
    var roomKey: DeviceRoom { .init(home: home, name: room, identifier: roomIdentifier) }
    var environmentControls: [Control] { controls.filter { $0.environmentMetric != nil } }
    var power: Control? { controls.first { $0.name == "on" || $0.name == "switch-status" } }
    /// Present familiar controls first, while retaining every discovered property.
    var presentationControls: [Control] {
        let order: [String]
        switch kind {
        case "light": order = ["brightness", "color-temperature"]
        case "air-conditioner": order = ["target-temperature", "mode", "fan-level"]
        case "air-purifier": order = ["pm2.5-density", "mode", "fan-level"]
        case "television", "tv-box", "stb": order = ["volume", "mute", "input-control"]
        default: order = ["electric-power"]
        }
        return controls.filter { control in
            control.id != power?.id && (control.environmentMetric == nil
                || (kind == "air-purifier" && control.environmentMetric == .pm25))
        }.enumerated().sorted {
            let lhs = order.firstIndex(of: $0.element.name) ?? order.count
            let rhs = order.firstIndex(of: $1.element.name) ?? order.count
            return lhs == rhs ? $0.offset < $1.offset : lhs < rhs
        }.map(\.element)
    }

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
        case "environment-sensor": "sensor.fill"
        case "television": "tv.fill"
        case "tv-box", "stb": "tv.and.mediabox"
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
    var unit: String? = nil
    var environmentMetric: EnvironmentMetric? {
        switch name {
        case "temperature": .temperature
        case "relative-humidity", "humidity": .humidity
        case "pm2.5-density": .pm25
        case "pm10-density": .pm10
        case "co2-density": .co2
        case "illuminance": .illuminance
        default: nil
        }
    }

    var environmentUnit: String {
        guard let metric = environmentMetric else { return "" }
        switch unit?.lowercased() {
        case "fahrenheit": return "°F"
        case "kelvin": return " K"
        case "celsius": return "°C"
        case "percentage": return "%"
        case "lux": return " lx"
        case "ppm": return " ppm"
        case "mg/m3", "mg/m³": return " mg/m³"
        default: return metric.unit
        }
    }

    var displayTitle: String {
        let zh = Locale.preferredLanguages.first?.hasPrefix("zh") == true
        if let metric = environmentMetric { return metric.title(chinese: zh) }
        return switch name {
        case "brightness": zh ? "亮度" : "Brightness"
        case "color-temperature": zh ? "色温" : "Color temperature"
        case "target-temperature": zh ? "设定温度" : "Target temperature"
        case "mode": zh ? "模式" : "Mode"
        case "fan-level": zh ? "风速" : "Fan speed"
        case "pm2.5-density": "PM2.5"
        case "electric-power": zh ? "功率" : "Power"
        case "volume": zh ? "音量" : "Volume"
        case "mute": zh ? "静音" : "Mute"
        case "input-control": zh ? "输入源" : "Input"
        default: title
        }
    }
    func displayValue(_ value: Double) -> String {
        let text = value.formatted(.number.grouping(.never))
        if environmentMetric != nil { return text + environmentUnit }
        return switch name {
        case "brightness": text + "%"
        case "color-temperature": text + " K"
        case "target-temperature": text + "°C"
        case "pm2.5-density": text + " μg/m³"
        case "electric-power": text + " W"
        case "volume": (unit == "percentage" || range?.first == 0 && range?.dropFirst().first == 100) ? text + "%" : text
        default: text
        }
    }
    struct Option: Codable, Hashable, Sendable { var value: Int; var title: String }
}

enum EnvironmentMetric: String, Codable, CaseIterable, Sendable {
    case temperature, humidity, pm25, pm10, co2, illuminance

    static let propertyNames: Set<String> = [
        "temperature", "relative-humidity", "humidity", "pm2.5-density", "pm10-density", "co2-density", "illuminance"
    ]

    func title(chinese: Bool = true) -> String {
        switch self {
        case .temperature: chinese ? "温度" : "Temperature"
        case .humidity: chinese ? "湿度" : "Humidity"
        case .pm25: "PM2.5"
        case .pm10: "PM10"
        case .co2: "CO₂"
        case .illuminance: chinese ? "照度" : "Illuminance"
        }
    }

    var unit: String {
        switch self {
        case .temperature: "°C"
        case .humidity: "%"
        case .pm25, .pm10: " μg/m³"
        case .co2: " ppm"
        case .illuminance: " lx"
        }
    }

    var symbol: String {
        switch self {
        case .temperature: "thermometer.medium"
        case .humidity: "humidity.fill"
        case .pm25, .pm10, .co2: "aqi.medium"
        case .illuminance: "sun.max.fill"
        }
    }
}

struct Snapshot: Codable, Sendable {
    var devices: [Device]
    var favorites: [String]
    var updated: Date
    var statusMessage: String? = nil
    // Empty string explicitly selects the automatic device symbol.
    var deviceIcons: [String: String]? = nil

    /// Disambiguate devices using their cloud location without changing the
    /// device name or identity stored by Xiaomi Home.
    func displayName(_ device: Device) -> String {
        let matches = devices.filter { $0.name.localizedCaseInsensitiveCompare(device.name) == .orderedSame }
        guard matches.count > 1 else { return device.name }

        let sameRoom = matches.filter { $0.room == device.room }
        var location = device.room
        if sameRoom.contains(where: { $0.home != device.home }) {
            location = "\(device.home) · \(device.room)"
        }
        let sameLocation = sameRoom.filter { $0.home == device.home }.sorted { $0.id < $1.id }
        let suffix: String
        if sameLocation.count > 1, let index = sameLocation.firstIndex(where: { $0.id == device.id }) {
            suffix = "（\(index + 1)）"
        } else {
            suffix = ""
        }
        return "\(location) · \(device.name)\(suffix)"
    }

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
    func widgetDevices(selectedIDs: [String]) -> [Device] {
        guard !selectedIDs.isEmpty else { return widgetDevices }
        var seen = Set<String>()
        return selectedIDs.compactMap { id in
            guard seen.insert(id).inserted else { return nil }
            return devices.first { $0.id == id }
        }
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
