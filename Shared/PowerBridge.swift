import Foundation

struct PowerRequest: Codable, Sendable {
    let id: UUID
    let deviceID: String
    /// nil means toggle the latest verified power state.
    let on: Bool?
    let createdAt: Date
}

struct PowerResponse: Codable, Sendable {
    let error: String?
}

enum PowerBridgeError: LocalizedError {
    case unavailable, timeout, failed(String)

    var errorDescription: String? {
        switch self {
        case .unavailable: "Mi Light is unavailable. Open the menu bar app and try again."
        case .timeout: "Mi Light did not confirm the operation in time."
        case .failed(let message): message
        }
    }
}

struct PowerBridge: Sendable {
    let directory: URL
    static let timeout: TimeInterval = 25

    static func shared() throws -> Self {
        guard let group = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.com.milight.shared") else {
            throw PowerBridgeError.unavailable
        }
        let directory = group.appendingPathComponent("PowerRequests", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        return Self(directory: directory)
    }

    func requestURL(_ id: UUID) -> URL {
        directory.appendingPathComponent("\(id.uuidString).request")
    }
    func responseURL(_ id: UUID) -> URL {
        directory.appendingPathComponent("\(id.uuidString).response")
    }
    func write<T: Encodable>(_ value: T, to url: URL) throws {
        // Set permissions before publishing the file. The other process may
        // consume it immediately after the final rename.
        let temporary = directory.appendingPathComponent(".\(UUID().uuidString).tmp")
        defer { try? FileManager.default.removeItem(at: temporary) }
        try JSONEncoder().encode(value).write(to: temporary, options: .withoutOverwriting)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: temporary.path)
        try FileManager.default.moveItem(at: temporary, to: url)
    }

    func submit(deviceID: String, on: Bool?, startHost: @Sendable () async throws -> Void) async throws {
        let request = PowerRequest(id: UUID(), deviceID: deviceID, on: on, createdAt: Date())
        let requestFile = requestURL(request.id)
        let responseFile = responseURL(request.id)
        let requestID = request.id.uuidString
        Diagnostics.event("widget.request.start", ["request": requestID, "operation": on.map { $0 ? "on" : "off" } ?? "toggle"])
        do {
            try write(request, to: requestFile)
            defer {
                try? FileManager.default.removeItem(at: requestFile)
                try? FileManager.default.removeItem(at: responseFile)
            }
            try await startHost()
            while Date().timeIntervalSince(request.createdAt) < Self.timeout {
                try Task.checkCancellation()
                if let data = try? Data(contentsOf: responseFile),
                   let response = try? JSONDecoder().decode(PowerResponse.self, from: data) {
                    if let error = response.error { throw PowerBridgeError.failed(error) }
                    Diagnostics.event("widget.request.success", ["request": requestID, "duration_ms": Diagnostics.milliseconds(since: request.createdAt)])
                    return
                }
                try await Task.sleep(for: .milliseconds(150))
            }
            throw PowerBridgeError.timeout
        } catch {
            Diagnostics.event("widget.request.failed", ["request": requestID, "duration_ms": Diagnostics.milliseconds(since: request.createdAt),
                                                        "error_type": Diagnostics.errorType(error)])
            throw error
        }
    }
}
