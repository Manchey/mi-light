import Foundation

struct EnvironmentSample: Codable, Identifiable, Equatable, Sendable {
    var date: Date
    var value: Double
    var id: Date { date }
}

struct EnvironmentHistory: Codable, Sendable {
    static let samplingInterval: TimeInterval = 300
    static let retention: TimeInterval = 7 * 24 * 3600
    var series: [String: [EnvironmentSample]] = [:]

    static func key(device: Device, control: Control) -> String {
        "\(device.id)|\(control.id)"
    }

    func samples(device: Device, control: Control, since date: Date) -> [EnvironmentSample] {
        (series[Self.key(device: device, control: control)] ?? []).filter { $0.date >= date }
    }

    static func segments(_ samples: [EnvironmentSample]) -> [[EnvironmentSample]] {
        var result: [[EnvironmentSample]] = []
        for sample in samples {
            if let previous = result.last?.last,
               sample.date.timeIntervalSince(previous.date) <= samplingInterval * 3 {
                result[result.count - 1].append(sample)
            } else {
                result.append([sample])
            }
        }
        return result
    }

    @discardableResult
    mutating func record(_ devices: [Device], at date: Date) -> Bool {
        var changed = false
        let cutoff = date.addingTimeInterval(-Self.retention)
        for key in Array(series.keys) {
            let previous = series[key] ?? []
            let retained = previous.filter { $0.date >= cutoff }
            if retained.count != previous.count {
                series[key] = retained.isEmpty ? nil : retained
                changed = true
            }
        }

        for device in devices where device.online {
            for control in device.environmentControls {
                guard let value = control.number, value.isFinite else { continue }
                let key = Self.key(device: device, control: control)
                var samples = series[key] ?? []
                guard samples.last.map({ date.timeIntervalSince($0.date) >= Self.samplingInterval }) ?? true else { continue }
                samples.append(.init(date: date, value: value))
                series[key] = samples
                changed = true
            }
        }
        return changed
    }
}

enum EnvironmentHistoryStore {
    private static func url(scope: String) -> URL {
        let safe = scope.replacingOccurrences(of: ":", with: "-")
        return FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/MiLight/Environment", isDirectory: true)
            .appendingPathComponent(safe + ".json")
    }

    static func load(scope: String) -> EnvironmentHistory {
        guard let data = try? Data(contentsOf: url(scope: scope)) else { return .init() }
        return (try? JSONDecoder().decode(EnvironmentHistory.self, from: data)) ?? .init()
    }

    static func save(_ history: EnvironmentHistory, scope: String) throws {
        let destination = url(scope: scope)
        let fm = FileManager.default
        try fm.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true,
                               attributes: [.posixPermissions: 0o700])
        try JSONEncoder().encode(history).write(to: destination, options: .atomic)
        try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: destination.path)
    }
}
