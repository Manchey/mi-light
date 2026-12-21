import Foundation
import Dispatch

/// Observes the shared app-group directory so WidgetKit control intents can
/// request authenticated operations without putting credentials in the extension.
@MainActor
final class PowerCommandServer {
    private var bridge: PowerBridge?
    private var source: DispatchSourceFileSystemObject?
    private var draining = false

    func start() {
        guard source == nil, let bridge = try? PowerBridge.shared() else { return }
        let fd = open(bridge.directory.path, O_EVTONLY)
        guard fd >= 0 else { return }
        self.bridge = bridge
        let watcher = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: .write, queue: .main)
        watcher.setEventHandler { [weak self] in
            Task { @MainActor in await self?.drain() }
        }
        watcher.setCancelHandler { close(fd) }
        source = watcher
        watcher.resume()
        Task { await drain() }
    }

    func stop() {
        source?.cancel()
        source = nil
    }

    private func drain() async {
        guard let bridge, !draining else { return }
        draining = true
        defer { draining = false }
        while true {
            let files = (try? FileManager.default.contentsOfDirectory(at: bridge.directory,
                          includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
            for file in files where ["response", "tmp"].contains(file.pathExtension) {
                if let modified = try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
                   Date().timeIntervalSince(modified) > PowerBridge.timeout * 3 {
                    try? FileManager.default.removeItem(at: file)
                }
            }
            let requests = files.filter { $0.pathExtension == "request" }.compactMap { file -> (URL, PowerRequest)? in
                guard let data = try? Data(contentsOf: file),
                      let request = try? JSONDecoder().decode(PowerRequest.self, from: data),
                      file == bridge.requestURL(request.id) else {
                    try? FileManager.default.removeItem(at: file)
                    return nil
                }
                return (file, request)
            }.sorted { $0.1.createdAt < $1.1.createdAt }
            guard let (file, request) = requests.first else { return }
            // Claim before processing, so a change notification cannot replay it.
            guard (try? FileManager.default.removeItem(at: file)) != nil else { continue }
            let started = Date()
            let requestID = request.id.uuidString
            Diagnostics.event("widget.host.received", ["request": requestID, "queue_ms": Diagnostics.milliseconds(since: request.createdAt)])
            let response: PowerResponse
            do {
                guard Date().timeIntervalSince(request.createdAt) < PowerBridge.timeout else { throw PowerBridgeError.timeout }
                if let on = request.on {
                    try await Model.shared.setPower(request.deviceID, on: on)
                } else {
                    try await Model.shared.toggle(request.deviceID)
                }
                response = PowerResponse(error: nil)
                Diagnostics.event("widget.host.success", ["request": requestID, "duration_ms": Diagnostics.milliseconds(since: started)])
            } catch {
                response = PowerResponse(error: error.localizedDescription)
                Diagnostics.event("widget.host.failed", ["request": requestID, "duration_ms": Diagnostics.milliseconds(since: started),
                                                         "error_type": Diagnostics.errorType(error)])
            }
            do { try bridge.write(response, to: bridge.responseURL(request.id)) }
            catch { Diagnostics.event("widget.host.response_failed", ["request": requestID, "error_type": Diagnostics.errorType(error)]) }
        }
    }
}
