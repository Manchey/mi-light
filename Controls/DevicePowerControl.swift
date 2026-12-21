import AppIntents
import SwiftUI
import WidgetKit

@available(macOS 26.0, *)
struct DevicePowerConfiguration: ControlConfigurationIntent {
    static let title: LocalizedStringResource = "Mi Light 米家设备"
    static let description = IntentDescription("选择要控制的米家设备。")
    @Parameter(title: "设备") var device: LightDeviceEntity?
    @Parameter(title: "图标") var icon: ControlIconStyle?
    @Parameter(title: "自定义 SF Symbol", description: "可输入任意有效的系统符号名称，例如 lamp.desk.fill。有效时优先于上方图标。")
    var customSymbol: String?
}

@available(macOS 26.0, *)
struct ControlDevicePowerIntent: SetValueIntent {
    static let title: LocalizedStringResource = "设置米家设备电源"
    static let supportedModes: IntentModes = .background

    @Parameter(title: "设备") var device: LightDeviceEntity?
    @Parameter(title: "开启") var value: Bool
    init() {}
    init(device: LightDeviceEntity?) { self.device = device }

    @MainActor func perform() async throws -> some IntentResult {
        guard let device else { throw PowerBridgeError.unavailable }
        try await PowerIntentHandler.execute(deviceID: device.id, on: value)
        return .result()
    }
}

@available(macOS 26.0, *)
struct DevicePowerControlProvider: AppIntentControlValueProvider {
    struct Value {
        var device: LightDeviceEntity?
        var name: String
        var icon: String
        var isOn: Bool
        var available: Bool
    }
    func previewValue(configuration: DevicePowerConfiguration) -> Value {
        let snapshot = Snapshot.load()
        let device = snapshot.devices.first { $0.id == configuration.device?.id }
        return .init(device: configuration.device, name: device?.name ?? configuration.device?.name ?? "米家设备",
                     icon: device.map { snapshot.deviceIcon($0, legacyName: configuration.customSymbol, legacyStyle: configuration.icon) } ?? "lightbulb.fill",
                     isOn: false, available: true)
    }
    func currentValue(configuration: DevicePowerConfiguration) async throws -> Value {
        let snapshot = Snapshot.load()
        let device = snapshot.devices.first { $0.id == configuration.device?.id }
        let name: String
        if let device, snapshot.devices.filter({ $0.name == device.name }).count > 1 {
            name = "\(device.room) · \(device.name)"
        } else {
            name = device?.name ?? configuration.device?.name ?? "选择米家设备"
        }
        return .init(device: configuration.device, name: name,
                     icon: device.map { snapshot.deviceIcon($0, legacyName: configuration.customSymbol, legacyStyle: configuration.icon) } ?? "power",
                     isOn: device?.power?.boolean == true,
                     available: device?.online == true && device?.power?.writable == true && device?.power?.boolean != nil)
    }
}

@available(macOS 26.0, *)
struct DevicePowerControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: "MiLight.DevicePower", provider: DevicePowerControlProvider()) { value in
            ControlWidgetToggle(isOn: value.isOn, action: ControlDevicePowerIntent(device: value.device)) {
                Label(value.name, systemImage: value.icon)
            } valueLabel: { on in
                Text(on ? "开启" : "关闭")
                    .controlWidgetStatus("\(value.name) · \(on ? "开启" : "关闭")")
            }
            .tint(.orange)
            .disabled(!value.available)
        }
        .displayName("Mi Light · 米家设备开关")
        .description("从控制中心或菜单栏开关一个米家设备。")
        .promptsForUserConfiguration()
    }
}

@main
struct MiLightControlsBundle: WidgetBundle {
    var body: some Widget {
        DevicePowerControl()
    }
}
