import Foundation

struct CustomScene: Codable, Identifiable, Equatable, Sendable {
    var id = UUID().uuidString
    var name: String
    var actions: [Action]
    var runID: String { "local:\(id)" }

    struct Action: Codable, Identifiable, Equatable, Sendable {
        var deviceID: String
        var on: Bool
        var id: String { deviceID }
    }

    struct Plan {
        var pending: [Action] = []
        var unavailable = 0
    }

    func plan(in snapshot: Snapshot) -> Plan {
        var result = Plan()
        var seen = Set<String>()
        for action in actions where seen.insert(action.deviceID).inserted {
            guard let device = snapshot.devices.first(where: { $0.id == action.deviceID }),
                  device.online, device.power?.writable == true || (!action.on && device.shutdownAction != nil) else {
                result.unavailable += 1
                continue
            }
            // Sending an explicit desired state is idempotent and avoids
            // trusting a cached state when another client changed the device.
            result.pending.append(action)
        }
        return result
    }
}

enum CustomSceneStore {
    private static func key(_ scope: String) -> String { "miLight.customScenes.\(scope)" }

    static func load(scope: String, defaults: UserDefaults = .standard) -> [CustomScene] {
        guard let data = defaults.data(forKey: key(scope)) else { return [] }
        return (try? JSONDecoder().decode([CustomScene].self, from: data)) ?? []
    }

    static func save(_ scenes: [CustomScene], scope: String, defaults: UserDefaults = .standard) throws {
        defaults.set(try JSONEncoder().encode(scenes), forKey: key(scope))
    }
}
