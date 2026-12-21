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

actor Cloud {
    private let specs = MiotSpecStore()
    private var client: MiCloudClient?
    func connect(_ session: MiSession) { client = MiCloudClient(session: session) }
    func disconnect() { client = nil }
    private func api() throws -> MiCloudClient {
        guard let client else { throw CloudError.login }
        return client
    }
    func discover() async throws -> [Device] {
        let api = try api()
        let rooms = try await MiCloudDiscovery.rooms(api)
        let result = try await MiCloudDiscovery.devices(api, rooms: rooms.rooms, retryUnresolved: true)
        let kinds = ["light", "air-conditioner", "air-purifier", "outlet", "switch", "plug"]
        let properties = ["on", "switch-status", "brightness", "color-temperature", "target-temperature", "mode", "fan-level", "pm2.5-density", "electric-power"]
        var devices: [Device] = []
        for record in result.devices {
            guard let spec = try? await specs.spec(model: record.model, specType: record.specType) else { continue }
            let kind = spec.shortName
            guard kinds.contains(kind) else { continue }
            let room = result.rooms.first { $0.dids.contains(record.did) || $0.dids.contains(record.miotDid) }
            let childServices = Set(result.devices.filter { $0.splitParentDid == record.did }.compactMap(\.splitSiid))
            let services = spec.services.filter { service in
                record.splitSiid.map { $0 == service.iid } ?? (!childServices.contains(service.iid) && (kinds.contains(service.shortName) || ["fan", "environment", "electricity"].contains(service.shortName)))
            }
            let controls = services.flatMap { service in
                service.properties.filter { properties.contains($0.shortName) && $0.isReadable && !($0.shortName == "mode" && service.shortName == "switch") }.map { property in
                    Control(did: record.miotDid, siid: service.iid, piid: property.iid, name: property.shortName,
                            title: property.description ?? property.shortName, writable: property.isWritable,
                            range: property.valueRange, options: property.valueList?.map { .init(value: $0.value, title: $0.description) })
                }
            }
            guard !controls.isEmpty else { continue }
            devices.append(Device(id: record.did, name: record.name, home: room?.homeName ?? "Home", room: room?.name ?? "Other",
                                  kind: kind, online: record.isOnline, controls: controls))
        }
        return try await refresh(devices)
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
    func write(_ control: Control, value: JSONValue) async throws {
        guard control.writable else { throw CloudError.unknown }
        if let number = value.doubleValue {
            if let options = control.options, !options.contains(where: { Double($0.value) == number }) { throw CloudError.unknown }
            if let range = control.range, range.count >= 2, !(range[0]...range[1]).contains(number) { throw CloudError.unknown }
        }
        let api = try api()
        try await api.setProps([.init(did: control.did, siid: control.siid, piid: control.piid, value: value)])
        let key = MiotPropKey(did: control.did, siid: control.siid, piid: control.piid)
        for _ in 0..<8 {
            let actual = try await api.getProps([key])[key]
            if actual == value || (value.doubleValue != nil && actual?.doubleValue == value.doubleValue) { return }
            try await Task.sleep(for: .milliseconds(650))
        }
        throw CloudError.unavailable
    }
}
