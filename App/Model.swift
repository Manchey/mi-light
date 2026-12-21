import SwiftUI
import WidgetKit
import MijiaCore
import CoreImage.CIFilterBuiltins

@MainActor @Observable
final class Model {
    static let shared = Model()
    private let cloud = Cloud()
    var snapshot: Snapshot
    var busy = false
    var signedIn = false
    var error: String?
    var qr: NSImage?
    var region = "cn"
    private var loginTask: Task<Void, Never>?
    private var lastWidgetReload = Date.distantPast

    init(snapshot: Snapshot = .load()) {
        self.snapshot = snapshot
    }

    func start() async {
        guard !signedIn, !busy else { return }
        busy = true
        defer { busy = false }
        do {
            if let session = try await Task.detached(operation: { try Credentials.load() }).value {
                await cloud.connect(session)
                signedIn = true
                busy = false
                await sync()
            }
        } catch { self.error = error.localizedDescription; NSLog("Mi Light operation failed: %@", error.localizedDescription) }
    }
    func login() {
        loginTask?.cancel()
        busy = true
        error = nil
        qr = nil
        loginTask = Task {
            do {
                let login = MiAccountLogin(region: region)
                let ticket = try await login.start()
                let filter = CIFilter.qrCodeGenerator()
                filter.message = Data(ticket.loginURL.absoluteString.utf8)
                if let output = filter.outputImage, let cg = CIContext().createCGImage(output, from: output.extent) {
                    qr = NSImage(cgImage: cg, size: NSSize(width: 240, height: 240))
                }
                let session = try await login.waitForScan(ticket)
                try Task.checkCancellation()
                let prior = try? await Task.detached { try Credentials.load() }.value
                try await Task.detached { try Credentials.save(session) }.value
                if prior?.historyScopeIdentifier != session.historyScopeIdentifier {
                    snapshot = .init(devices: [], favorites: [], updated: Date())
                    try publish()
                }
                await cloud.connect(session)
                signedIn = true
                qr = nil
                busy = false
                await sync()
            } catch {
                if !Task.isCancelled { self.error = error.localizedDescription; busy = false; qr = nil }
            }
        }
    }
    func cancelLogin() {
        loginTask?.cancel()
        qr = nil
        busy = false
    }
    func logout() async {
        cancelLogin()
        do {
            try await Task.detached { try Credentials.clear() }.value
            await cloud.disconnect()
            signedIn = false
            snapshot = .init(devices: [], favorites: [], updated: Date())
            try publish()
        } catch { self.error = error.localizedDescription; NSLog("Mi Light operation failed: %@", error.localizedDescription) }
    }
    func sync() async {
        guard signedIn, !busy else { return }
        busy = true
        defer { busy = false }
        do {
            snapshot.devices = try await cloud.discover()
            NSLog("Mi Light synced %d supported devices", snapshot.devices.count)
            snapshot.updated = Date()
            snapshot.statusMessage = nil
            try publish()
            error = nil
        } catch { handleSyncFailure(error) }
    }
    func refresh() async {
        guard signedIn, !busy else { return }
        busy = true
        defer { busy = false }
        do {
            let previous = snapshot.devices
            let hadError = snapshot.statusMessage != nil
            snapshot.devices = try await cloud.refresh(snapshot.devices)
            snapshot.updated = Date()
            snapshot.statusMessage = nil
            try publish(forceWidgetReload: previous != snapshot.devices || hadError)
            error = nil
        } catch { handleSyncFailure(error) }
    }
    private func handleSyncFailure(_ failure: Error) {
        error = failure.localizedDescription
        let previousMessage = snapshot.statusMessage
        if let cloudError = failure as? MiCloudError, cloudError == .sessionExpired {
            signedIn = false
            snapshot.statusMessage = "Sign in again"
            snapshot.devices = snapshot.devices.map { device in
                var stale = device
                stale.online = false
                return stale
            }
        } else {
            snapshot.statusMessage = "Refresh failed"
        }
        try? publish(forceWidgetReload: snapshot.statusMessage != previousMessage)
    }
    func favorite(_ id: String) {
        guard snapshot.devices.contains(where: { $0.id == id }) else { return }
        if snapshot.favorites.contains(id) { snapshot.favorites.removeAll { $0 == id } }
        else { snapshot.favorites.append(id) }
        do { try publish() } catch { self.error = error.localizedDescription; NSLog("Mi Light operation failed: %@", error.localizedDescription) }
    }
    func setDeviceIcon(_ id: String, symbol: String) {
        guard snapshot.devices.contains(where: { $0.id == id }) else { return }
        let previous = snapshot.deviceIcons
        snapshot.deviceIcons = (previous ?? [:]).merging([id: symbol]) { _, new in new }
        do { try publish() } catch {
            snapshot.deviceIcons = previous
            self.error = error.localizedDescription
        }
    }
    private func publish(forceWidgetReload: Bool = true) throws {
        try snapshot.save()
        if forceWidgetReload || Date().timeIntervalSince(lastWidgetReload) >= 900 {
            WidgetCenter.shared.reloadTimelines(ofKind: "MiLightWidget")
            if #available(macOS 26.0, *) {
                ControlCenter.shared.reloadControls(ofKind: "MiLight.DevicePower")
            }
            lastWidgetReload = Date()
        }
    }
    func set(deviceID: String, controlID: String, value: JSONValue) async throws {
        if !signedIn { await start() }
        while busy { try await Task.sleep(for: .milliseconds(100)) }
        guard signedIn, !busy, let device = snapshot.devices.first(where: { $0.id == deviceID }),
              let control = device.controls.first(where: { $0.id == controlID }) else { throw CloudError.unknown }
        busy = true
        defer { busy = false }
        do {
            try await cloud.write(control, value: value)
            snapshot.devices = try await cloud.refresh(snapshot.devices)
            snapshot.updated = Date()
            snapshot.statusMessage = nil
            try publish()
            error = nil
        } catch {
            self.error = error.localizedDescription
            snapshot.statusMessage = "Control failed"
            try? publish()
            throw error
        }
    }
    func setPower(_ id: String, on: Bool) async throws {
        if !signedIn { await start() }
        while busy { try await Task.sleep(for: .milliseconds(100)) }
        guard let device = snapshot.devices.first(where: { $0.id == id }), let control = device.power, control.writable else { throw CloudError.unknown }
        try await set(deviceID: id, controlID: control.id, value: .bool(on))
    }
    func toggle(_ id: String) async throws {
        if !signedIn { await start() }
        while busy { try await Task.sleep(for: .milliseconds(100)) }
        await refresh()
        guard snapshot.statusMessage == nil, let device = snapshot.devices.first(where: { $0.id == id }), let control = device.power,
              let power = control.boolean, device.online else { throw CloudError.unknown }
        try await set(deviceID: id, controlID: control.id, value: .bool(!power))
    }
}
