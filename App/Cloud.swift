import Foundation
import Security
import MijiaCore

enum CloudError: LocalizedError {
    case keychain(OSStatus), login, unknown, unavailable
    var errorDescription: String? {
        switch self {
        case .keychain(let status): "Keychain: \(status)"
        case .login: "Sign in to Xiaomi Home first."
        case .unknown: "Device state is unavailable."
        case .unavailable: "Device did not confirm the requested value."
        }
    }
}

enum Credentials {
    // The locally ad-hoc-signed development build uses its own Keychain item.
    // Published builds retain a version-independent service.
    #if DEBUG
    private static let service = "com.milight.account.v15"
    #else
    private static let service = "com.milight.account.v3"
    #endif
    static var query: [String: Any] { [kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: service, kSecAttrAccount as String: "xiaomi-cloud"] }
    static func load() throws -> MiSession? {
        var lookup = query
        lookup[kSecReturnData as String] = true
        var result: CFTypeRef?
        let status = SecItemCopyMatching(lookup as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data else { throw CloudError.keychain(status) }
        return try JSONDecoder().decode(MiSession.self, from: data)
    }
    static func save(_ session: MiSession) throws {
        let data = try JSONEncoder().encode(session)
        var item = query
        item[kSecValueData as String] = data
        var status = SecItemAdd(item as CFDictionary, nil)
        if status == errSecDuplicateItem { status = SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary) }
        guard status == errSecSuccess else { throw CloudError.keychain(status) }
    }
    static func clear() throws {
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw CloudError.keychain(status) }
    }
}

struct ManualScene: Identifiable, Sendable {
    var cloud: MiCloudScene
    var home: String
    var id: String { "\(cloud.homeId):\(cloud.id)" }
    var name: String { cloud.name }
}

struct SceneDiscovery: Sendable {
    var scenes: [ManualScene]
    var failedHomes: Int
}

actor Cloud {
    private let specs = MiotSpecStore()
    private var client: MiCloudClient?
    private var userID = ""
    private var discoveredRooms: [MiRoom] = []
    private var roomDiscoveryFailed = false

    func connect(_ session: MiSession) {
        client = MiCloudClient(session: session)
        userID = session.userId
        discoveredRooms = []
        roomDiscoveryFailed = false
    }

    func disconnect() {
        client = nil
        userID = ""
        discoveredRooms = []
        roomDiscoveryFailed = false
    }
    private func api() throws -> MiCloudClient {
        guard let client else { throw CloudError.login }
        return client
    }
    func discover() async throws -> [Device] {
        let api = try api()
        let rooms = try await MiCloudDiscovery.rooms(api)
        let result = try await MiCloudDiscovery.devices(api, rooms: rooms.error == nil ? rooms.rooms : discoveredRooms, retryUnresolved: true)
        discoveredRooms = result.rooms
        roomDiscoveryFailed = rooms.error != nil
        let kinds = ["light", "air-conditioner", "air-purifier", "outlet", "switch", "plug", "television", "tv-box", "stb"]
        let properties: Set<String> = ["on", "switch-status", "brightness", "color-temperature", "target-temperature", "mode", "fan-level", "electric-power"]
        let televisionProperties: Set<String> = ["volume", "mute", "input-control"]
        let televisionKinds: Set<String> = ["television", "tv-box", "stb"]
        let environmental = EnvironmentMetric.propertyNames
        var devices: [Device] = []
        for record in result.devices {
            guard let spec = try? await specs.spec(model: record.model, specType: record.specType) else { continue }
            let kind = spec.shortName
            let controllable = kinds.contains(kind)
            let ids = [record.did, record.miotDid]
            let room = room(for: ids, in: result.rooms)
            let childServices = Set(result.devices.filter { $0.splitParentDid == record.did }.compactMap(\.splitSiid))
            let services = spec.services.filter { service in
                let withinDevice = record.splitSiid.map { $0 == service.iid } ?? !childServices.contains(service.iid)
                return withinDevice
            }
            let controls = services.flatMap { service in
                let controlService = controllable && (kinds.contains(service.shortName)
                    || ["fan", "environment", "electricity"].contains(service.shortName)
                    || record.splitSiid != nil)
                let televisionService = televisionKinds.contains(kind)
                    && (televisionKinds.contains(service.shortName) || ["speaker", "remote-control"].contains(service.shortName))
                let environmentService = service.shortName.contains("environment") || service.shortName.contains("sensor")
                    || ["air-quality-monitor", "air-monitor", "air-purifier", "air-conditioner"].contains(service.shortName)
                return service.properties.filter { property in
                    guard property.isReadable else { return false }
                    if environmentService && environmental.contains(property.shortName) { return true }
                    if televisionService && televisionProperties.contains(property.shortName) { return true }
                    return controlService && properties.contains(property.shortName)
                        && !(property.shortName == "mode" && service.shortName == "switch")
                }.map { property in
                    Control(did: record.miotDid, siid: service.iid, piid: property.iid, name: property.shortName,
                            title: property.description ?? property.shortName, writable: property.isWritable,
                            range: property.valueRange, options: property.valueList?.map { .init(value: $0.value, title: $0.description) }, unit: property.unit)
                }
            }
            let shutdown: DeviceAction?
            if televisionKinds.contains(kind) {
                let candidates = services.filter { televisionKinds.contains($0.shortName) || $0.shortName == "remote-control" }
                shutdown = candidates.compactMap { service in
                    service.actions.first { $0.shortName == "turn-off" && $0.inputProperties.isEmpty }
                        .map { DeviceAction(did: record.miotDid, siid: service.iid, aiid: $0.iid) }
                }.first
            } else {
                shutdown = nil
            }
            guard !controls.isEmpty || shutdown != nil else { continue }
            devices.append(Device(id: record.did, name: record.name, home: room?.homeName ?? "Home", room: room.map { $0.name.isEmpty ? "未分配房间" : $0.name } ?? "Other",
                                  kind: controllable ? kind : "environment-sensor", online: record.isOnline, controls: controls,
                                  roomIdentifier: room.flatMap { $0.homeId.isEmpty || $0.id.isEmpty ? nil : "\($0.homeId):\($0.id)" },
                                  shutdownAction: shutdown))
        }
        return try await refresh(devices)
    }
    func discoverScenes() async throws -> SceneDiscovery {
        let api = try api()
        var seen = Set<String>()
        var scenes: [ManualScene] = []
        var failures = roomDiscoveryFailed ? 1 : 0

        for room in discoveredRooms where !room.homeId.isEmpty && !seen.contains(room.homeId) {
            guard let owner = MiCloudScene.ownerUid(for: room, userId: userID) else { continue }
            seen.insert(room.homeId)
            do {
                let items = try await api.manualScenes(homeId: room.homeId, ownerUid: owner)
                scenes += items.map { ManualScene(cloud: $0, home: room.homeName) }
            } catch MiCloudError.sessionExpired {
                throw MiCloudError.sessionExpired
            } catch {
                failures += 1
            }
        }
        return .init(scenes: scenes, failedHomes: failures)
    }

    func runScene(_ scene: ManualScene) async throws {
        try await api().runManualScene(scene.cloud)
    }

    private func room(for ids: [String], in rooms: [MiRoom]) -> MiRoom? {
        rooms.first { !$0.name.isEmpty && $0.dids.contains(where: ids.contains) }
            ?? rooms.first { $0.dids.contains(where: ids.contains) }
    }

    func refreshLocations(_ devices: [Device]) async throws -> [Device] {
        let outcome = try await MiCloudDiscovery.rooms(api())
        // A temporary room endpoint failure must not erase known locations.
        guard outcome.error == nil else { return devices }
        return devices.map { device in
            var updated = device
            let ids = [device.id] + device.controls.map(\.did) + [device.shutdownAction?.did].compactMap { $0 }
            guard let room = room(for: ids, in: outcome.rooms) else { return device }
            updated.home = room.homeName
            updated.room = room.name.isEmpty ? "未分配房间" : room.name
            updated.roomIdentifier = room.homeId.isEmpty || room.id.isEmpty ? nil : "\(room.homeId):\(room.id)"
            return updated
        }
    }

    func refresh(_ devices: [Device]) async throws -> [Device] {
        let api = try api()
        let keys = Array(Set(devices.flatMap { $0.controls.map { MiotPropKey(did: $0.did, siid: $0.siid, piid: $0.piid) } }))
        let values = try await api.getProps(keys)
        return devices.map { device in
            var updated = device
            updated.controls = device.controls.map { control in
                var c = control
                let value = values[MiotPropKey(did: c.did, siid: c.siid, piid: c.piid)]
                c.boolean = value?.boolValue
                c.number = value?.doubleValue
                return c
            }
            updated.online = updated.controls.contains { $0.boolean != nil || $0.number != nil }
            return updated
        }
    }
    func shutdown(_ action: DeviceAction) async throws {
        try await api().action(.init(did: action.did, siid: action.siid, aiid: action.aiid))
    }

    func write(_ control: Control, value: JSONValue, confirm: Bool = true) async throws {
        guard control.writable else { throw CloudError.unknown }
        if let number = value.doubleValue {
            if let options = control.options, !options.contains(where: { Double($0.value) == number }) { throw CloudError.unknown }
            if let range = control.range, range.count >= 2, !(range[0]...range[1]).contains(number) { throw CloudError.unknown }
        }
        let api = try api()
        try await api.setProps([.init(did: control.did, siid: control.siid, piid: control.piid, value: value)])
        guard confirm else { return }
        let key = MiotPropKey(did: control.did, siid: control.siid, piid: control.piid)
        for _ in 0..<8 {
            let actual = try await api.getProps([key])[key]
            if actual == value || (value.doubleValue != nil && actual?.doubleValue == value.doubleValue) { return }
            try await Task.sleep(for: .milliseconds(650))
        }
        throw CloudError.unavailable
    }
}
