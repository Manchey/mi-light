import AppIntents
import Foundation
#if WIDGET
import AppKit
#endif

struct LightDeviceEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Smart device"
    static let defaultQuery = DeviceQuery()
    var id: String
    var name: String
    var room: String? = nil

    init(id: String, name: String, room: String? = nil) {
        self.id = id
        self.name = name
        self.room = room
    }

    init(_ device: Device) {
        self.init(id: device.id, name: device.name, room: device.room)
    }

    var displayRepresentation: DisplayRepresentation {
        if let room, !room.isEmpty {
            return DisplayRepresentation(title: "\(name)", subtitle: "\(room)")
        }
        return DisplayRepresentation(title: "\(name)")
    }
}

struct DeviceQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [LightDeviceEntity] {
        Snapshot.load().devices.filter { identifiers.contains($0.id) }.map(LightDeviceEntity.init)
    }
    func suggestedEntities() async throws -> [LightDeviceEntity] {
        Snapshot.load().devices.filter { $0.power?.writable == true }.map(LightDeviceEntity.init)
    }
}

struct ToggleDeviceIntent: AppIntent {
    static let title: LocalizedStringResource = "Toggle smart device"
    static let description = IntentDescription("Toggle a Xiaomi Home device.")
    static let openAppWhenRun: Bool = false
    @available(macOS 26.0, *)
    static var supportedModes: IntentModes { .background }
    @Parameter(title: "Device") var device: LightDeviceEntity
    init() {}
    init(device: Device) { self.device = .init(device) }
    @MainActor func perform() async throws -> IntentResultContainer<Never, Never, Never, Never> {
        try await PowerIntentHandler.execute(deviceID: device.id, on: nil)
        return .result()
    }
}

struct SetDevicePowerIntent: AppIntent {
    static let title: LocalizedStringResource = "Set smart device power"
    static let description = IntentDescription("Turn a Xiaomi Home device on or off.")
    static let openAppWhenRun: Bool = false
    @available(macOS 26.0, *)
    static var supportedModes: IntentModes { .background }
    @Parameter(title: "Device") var device: LightDeviceEntity
    @Parameter(title: "On") var on: Bool
    init() {}
    init(device: Device, on: Bool) { self.device = .init(device); self.on = on }
    @MainActor func perform() async throws -> IntentResultContainer<Never, Never, Never, Never> {
        try await PowerIntentHandler.execute(deviceID: device.id, on: on)
        return .result()
    }
}

@MainActor
enum PowerIntentHandler {
    static func execute(deviceID: String, on: Bool?) async throws {
        #if WIDGET
        let bridge = try PowerBridge.shared()
        try await bridge.submit(deviceID: deviceID, on: on) {
            try await ensureHostRunning()
        }
        #else
        if let on {
            try await Model.shared.setPower(deviceID, on: on)
        } else {
            try await Model.shared.toggle(deviceID)
        }
        #endif
    }

    #if WIDGET
    private static func ensureHostRunning() async throws {
        guard NSRunningApplication.runningApplications(withBundleIdentifier: "com.milight.app").isEmpty else { return }
        // The containing app is a menu-bar agent. A control may start it
        // without asking macOS to activate the app or open a window.
        let app = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        configuration.addsToRecentItems = false
        configuration.arguments = ["--background-control"]
        _ = try await NSWorkspace.shared.openApplication(at: app, configuration: configuration)
    }
    #endif
}

#if !WIDGET
struct MiLightShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: ToggleDeviceIntent(), phrases: ["Toggle a device with \(.applicationName)"], shortTitle: "Toggle device", systemImageName: "power")
        AppShortcut(intent: SetDevicePowerIntent(), phrases: ["Set device power with \(.applicationName)"], shortTitle: "Set device power", systemImageName: "power.circle")
    }
}
#endif
