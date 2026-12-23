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
    private(set) var deviceOperations: [String: String] = [:]
    private(set) var deviceErrors: [String: String] = [:]
    private(set) var customScenes: [CustomScene] = []
    private var accountScope: String?
    var environmentHistory = EnvironmentHistory()
    private(set) var environmentHistoryError: String?
    private var customSceneDeviceIDs: Set<String> = []
    var scenes: [ManualScene] = []
    private(set) var sceneDiscoveryError: String?
    private(set) var runningScene: String?
    private(set) var sceneResults: [String: String] = [:]
    private(set) var sceneFailures: Set<String> = []
    var signedIn = false
    var error: String?
    var qr: NSImage?
    var region = "cn"
    private var loginTask: Task<Void, Never>?
    private var lastWidgetReload = Date.distantPast
    private var lastDeviceDiscovery = Date.distantPast
    private(set) var sliderValues: [String: [String: Double]] = [:]
    private var pendingSliderValues: [String: [String: Double]] = [:]

    init(snapshot: Snapshot = .load()) {
        self.snapshot = snapshot
    }

    func start() async {
        guard !signedIn, !busy, deviceOperations.isEmpty, runningScene == nil else { return }
        busy = true
        defer { busy = false }
        do {
            if let session = try await Task.detached(operation: { try Credentials.load() }).value {
                await cloud.connect(session)
                loadAccountData(scope: session.historyScopeIdentifier)
                signedIn = true
                Diagnostics.event("auth.restored")
                busy = false
                await sync()
            }
        } catch { self.error = error.localizedDescription; Diagnostics.event("operation.failed", ["error_type": Diagnostics.errorType(error)]) }
    }
    func login() {
        Diagnostics.event("auth.login.start")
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
                loadAccountData(scope: session.historyScopeIdentifier)
                signedIn = true
                Diagnostics.event("auth.login.success")
                qr = nil
                busy = false
                await sync()
            } catch {
                if !Task.isCancelled {
                    Diagnostics.event("auth.login.failed", ["error_type": Diagnostics.errorType(error)])
                    self.error = error.localizedDescription
                    busy = false
                    qr = nil
                }
            }
        }
    }
    func cancelLogin() {
        loginTask?.cancel()
        qr = nil
        busy = false
    }
    func logout() async {
        if loginTask != nil && !signedIn { cancelLogin() }
        while busy || !deviceOperations.isEmpty || runningScene != nil {
            try? await Task.sleep(for: .milliseconds(100))
        }
        busy = true
        defer { busy = false }
        do {
            try await Task.detached { try Credentials.clear() }.value
            await cloud.disconnect()
            signedIn = false
            Diagnostics.event("auth.logout")
            deviceErrors.removeAll()
            customScenes.removeAll()
            accountScope = nil
            environmentHistory = .init()
            environmentHistoryError = nil
            scenes.removeAll()
            sceneResults.removeAll()
            sceneFailures.removeAll()
            sceneDiscoveryError = nil
            snapshot = .init(devices: [], favorites: [], updated: Date())
            try publish()
        } catch { self.error = error.localizedDescription; Diagnostics.event("operation.failed", ["error_type": Diagnostics.errorType(error)]) }
    }
    func sync() async {
        guard signedIn, !busy, deviceOperations.isEmpty, runningScene == nil else { return }
        busy = true
        let started = Date()
        Diagnostics.event("cloud.sync.start")
        defer { busy = false }
        do {
            snapshot.devices = try await cloud.discover()
            lastDeviceDiscovery = Date()
            NSLog("Mi Light synced %d supported devices", snapshot.devices.count)
            snapshot.updated = Date()
            snapshot.statusMessage = nil
            recordEnvironment(snapshot.devices)
            deviceErrors.removeAll()
            try publish()
            error = nil
            do {
                let result = try await cloud.discoverScenes()
                scenes = result.scenes
                NSLog("Mi Light synced %d manual scenes; %d home errors", scenes.count, result.failedHomes)
                Diagnostics.event("cloud.scenes.sync", ["count": String(scenes.count), "failed_homes": String(result.failedHomes)])
                sceneDiscoveryError = result.failedHomes > 0 ? "部分场景未能同步，请重试" : nil
                let validSceneIDs = Set(scenes.map(\.id) + customScenes.map(\.runID))
                sceneResults = sceneResults.filter { validSceneIDs.contains($0.key) }
                sceneFailures = sceneFailures.filter { validSceneIDs.contains($0) }
            } catch MiCloudError.sessionExpired {
                handleSyncFailure(MiCloudError.sessionExpired)
            } catch {
                sceneDiscoveryError = "场景同步失败：\(error.localizedDescription)"
                Diagnostics.event("cloud.scenes.failed", ["error_type": Diagnostics.errorType(error)])
            }
            Diagnostics.event("cloud.sync.completed", ["devices": String(snapshot.devices.count), "signed_in": String(signedIn), "duration_ms": Diagnostics.milliseconds(since: started)])
        } catch {
            Diagnostics.event("cloud.sync.failed", ["duration_ms": Diagnostics.milliseconds(since: started), "error_type": Diagnostics.errorType(error)])
            handleSyncFailure(error)
        }
    }
    func refreshPeriodically() async {
        if Date().timeIntervalSince(lastDeviceDiscovery) >= 300 {
            await sync()
        } else {
            await refresh()
        }
    }

    func refresh() async {
        guard signedIn, !busy, deviceOperations.isEmpty, runningScene == nil else {
            if signedIn { Diagnostics.event("cloud.refresh.skipped", ["busy": String(busy), "operations": String(deviceOperations.count), "scene_running": String(runningScene != nil)]) }
            return
        }
        busy = true
        let started = Date()
        Diagnostics.event("cloud.refresh.start", ["devices": String(snapshot.devices.count)])
        defer { busy = false }
        do {
            let previous = snapshot.devices
            let hadError = snapshot.statusMessage != nil
            let located = try await cloud.refreshLocations(snapshot.devices)
            snapshot.devices = try await cloud.refresh(located)
            snapshot.updated = Date()
            snapshot.statusMessage = nil
            recordEnvironment(snapshot.devices)
            deviceErrors.removeAll()
            try publish(forceWidgetReload: previous != snapshot.devices || hadError)
            error = nil
            Diagnostics.event("cloud.refresh.success", ["duration_ms": Diagnostics.milliseconds(since: started), "changed": String(previous != snapshot.devices)])
        } catch {
            Diagnostics.event("cloud.refresh.failed", ["duration_ms": Diagnostics.milliseconds(since: started), "error_type": Diagnostics.errorType(error)])
            handleSyncFailure(error)
        }
    }
    private func handleSyncFailure(_ failure: Error) {
        error = failure.localizedDescription
        let previousMessage = snapshot.statusMessage
        if let cloudError = failure as? MiCloudError, cloudError == .sessionExpired {
            signedIn = false
            scenes.removeAll()
            sceneResults.removeAll()
            sceneFailures.removeAll()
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
    func isDeviceBusy(_ device: Device) -> Bool {
        if deviceOperations[device.id] != nil { return true }
        guard let runningScene else { return false }
        return runningScene.hasPrefix("local:") ? customSceneDeviceIDs.contains(device.id) : true
    }

    private func recordEnvironment(_ devices: [Device]) {
        guard let accountScope else { return }
        let changed = environmentHistory.record(devices, at: Date())
        guard changed || environmentHistoryError != nil else { return }
        do {
            try EnvironmentHistoryStore.save(environmentHistory, scope: accountScope)
            environmentHistoryError = nil
        } catch {
            environmentHistoryError = "环境历史保存失败"
        }
    }

    private func loadAccountData(scope: String) {
        accountScope = scope
        customScenes = CustomSceneStore.load(scope: scope)
        environmentHistory = EnvironmentHistoryStore.load(scope: scope)
        environmentHistoryError = nil
        sceneResults.removeAll()
        sceneFailures.removeAll()
    }

    @discardableResult
    func saveCustomScene(_ scene: CustomScene) -> Bool {
        guard signedIn, let accountScope, !scene.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !scene.actions.isEmpty, Set(scene.actions.map(\.deviceID)).count == scene.actions.count,
              runningScene == nil else { return false }
        var updated = customScenes
        if let index = updated.firstIndex(where: { $0.id == scene.id }) {
            updated[index] = scene
        } else {
            updated.append(scene)
        }
        do {
            try CustomSceneStore.save(updated, scope: accountScope)
            customScenes = updated
            sceneResults[scene.runID] = nil
            sceneFailures.remove(scene.runID)
            return true
        } catch {
            self.error = error.localizedDescription
            return false
        }
    }

    func deleteCustomScene(_ scene: CustomScene) {
        guard signedIn, let accountScope, runningScene == nil else { return }
        let updated = customScenes.filter { $0.id != scene.id }
        do {
            try CustomSceneStore.save(updated, scope: accountScope)
            customScenes = updated
            sceneResults[scene.runID] = nil
            sceneFailures.remove(scene.runID)
        } catch { self.error = error.localizedDescription }
    }

    func runCustomScene(_ scene: CustomScene) async {
        guard signedIn, !busy, runningScene == nil, deviceOperations.isEmpty,
              let current = customScenes.first(where: { $0.id == scene.id }) else { return }
        let plan = current.plan(in: snapshot)
        let started = Date()
        Diagnostics.event("scene.custom.start", ["actions": String(current.actions.count)])
        runningScene = current.runID
        customSceneDeviceIDs = Set(current.actions.map(\.deviceID))
        sceneResults[current.runID] = nil
        sceneFailures.remove(current.runID)
        defer { runningScene = nil; customSceneDeviceIDs.removeAll() }
        var successes = 0
        for start in stride(from: 0, to: plan.pending.count, by: 3) {
            let batch = plan.pending[start..<min(start + 3, plan.pending.count)]
            successes += await withTaskGroup(of: Bool.self) { group in
                for action in batch {
                    group.addTask {
                        do {
                            try await self.setPower(action.deviceID, on: action.on)
                            return true
                        } catch { return false }
                    }
                }
                var count = 0
                for await success in group where success { count += 1 }
                return count
            }
        }
        let failures = plan.pending.count - successes
        var result = "已完成 \(successes)/\(current.actions.count) 台"
        if failures > 0 { result += " · \(failures) 台失败" }
        if plan.unavailable > 0 { result += " · \(plan.unavailable) 台不可用" }
        sceneResults[current.runID] = result
        if failures + plan.unavailable > 0 { sceneFailures.insert(current.runID) }
        Diagnostics.event("scene.custom.completed", ["successes": String(successes), "failures": String(failures),
                                                     "unavailable": String(plan.unavailable), "duration_ms": Diagnostics.milliseconds(since: started)])
    }

    func runScene(_ scene: ManualScene) async {
        guard signedIn, !busy, deviceOperations.isEmpty, runningScene == nil,
              let currentScene = scenes.first(where: { $0.id == scene.id }) else { return }
        busy = true
        runningScene = scene.id
        let started = Date()
        Diagnostics.event("scene.cloud.start")
        sceneResults[scene.id] = nil
        sceneFailures.remove(scene.id)
        defer { busy = false; runningScene = nil }
        do {
            try await cloud.runScene(currentScene)
            sceneResults[scene.id] = "已执行"
            Diagnostics.event("scene.cloud.accepted", ["duration_ms": Diagnostics.milliseconds(since: started)])
            // The server accepts the scene; its individual actions may complete
            // asynchronously. Reconcile devices immediately afterwards.
            try? await Task.sleep(for: .seconds(1))
            do {
                snapshot.devices = try await cloud.refresh(snapshot.devices)
                snapshot.updated = Date()
                snapshot.statusMessage = nil
                recordEnvironment(snapshot.devices)
                try publish()
            } catch { handleSyncFailure(error) }
        } catch {
            Diagnostics.event("scene.cloud.failed", ["duration_ms": Diagnostics.milliseconds(since: started), "error_type": Diagnostics.errorType(error)])
            sceneResults[scene.id] = "执行失败：\(error.localizedDescription)"
            sceneFailures.insert(scene.id)
            if let cloudError = error as? MiCloudError, cloudError == .sessionExpired {
                handleSyncFailure(error)
            }
        }
    }

    func prioritizeFavorite(_ id: String) {
        guard snapshot.favorites.contains(id), snapshot.favorites.first != id else { return }
        snapshot.favorites.removeAll { $0 == id }
        snapshot.favorites.insert(id, at: 0)
        do { try publish() } catch { self.error = error.localizedDescription }
    }

    func favorite(_ id: String) {
        guard snapshot.devices.contains(where: { $0.id == id }) else { return }
        if snapshot.favorites.contains(id) { snapshot.favorites.removeAll { $0 == id } }
        else { snapshot.favorites.append(id) }
        do { try publish() } catch { self.error = error.localizedDescription; Diagnostics.event("operation.failed", ["error_type": Diagnostics.errorType(error)]) }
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
            Diagnostics.event("widget.reload.requested")
            WidgetCenter.shared.reloadTimelines(ofKind: "MiLightWidget")
            WidgetCenter.shared.reloadTimelines(ofKind: "MiLightSelectedWidget")
            if #available(macOS 26.0, *) {
                ControlCenter.shared.reloadControls(ofKind: "MiLight.DevicePower")
            }
            lastWidgetReload = Date()
        }
    }
    func canAdjustSlider(_ device: Device) -> Bool {
        device.online && (sliderValues[device.id] != nil || !isDeviceBusy(device))
    }

    func adjustSlider(deviceID: String, controlID: String, value: Double) {
        guard signedIn, let device = snapshot.devices.first(where: { $0.id == deviceID }),
              canAdjustSlider(device),
              let control = device.controls.first(where: { $0.id == controlID }),
              control.writable, value != (sliderValues[deviceID]?[controlID] ?? control.number) else { return }
        let isNew = sliderValues[deviceID] == nil
        sliderValues[deviceID, default: [:]][controlID] = value
        pendingSliderValues[deviceID, default: [:]][controlID] = value
        guard isNew else { return }
        deviceOperations[deviceID] = "正在调整"
        deviceErrors[deviceID] = nil
        Task { await drainSliderValues(deviceID: deviceID) }
    }

    // Serialize writes per device and retain only the newest value for each
    // property while a request is in flight. Confirm the final values once the
    // stream is quiet, so slow readbacks do not block pointer movement.
    private func drainSliderValues(deviceID: String) async {
        defer {
            pendingSliderValues[deviceID] = nil
            sliderValues[deviceID] = nil
            deviceOperations[deviceID] = nil
        }
        let started = Date()
        Diagnostics.event("device.slider.start")
        do {
            while busy { try await Task.sleep(for: .milliseconds(100)) }
            while signedIn {
                let pending = pendingSliderValues.removeValue(forKey: deviceID) ?? [:]
                guard var device = snapshot.devices.first(where: { $0.id == deviceID }) else { throw CloudError.unknown }
                for (controlID, value) in pending.sorted(by: { $0.key < $1.key }) {
                    guard let index = device.controls.firstIndex(where: { $0.id == controlID }) else { throw CloudError.unknown }
                    try await cloud.write(device.controls[index], value: .number(value), confirm: false)
                    device.controls[index].number = value
                    mergeDevice(device)
                }
                // Bound the write rate, including rapid keyboard or trackpad changes.
                try await Task.sleep(for: .milliseconds(180))
                if pendingSliderValues[deviceID] != nil { continue }

                let expected = sliderValues[deviceID] ?? [:]
                var confirmed = false
                for _ in 0..<8 {
                    if pendingSliderValues[deviceID] != nil { break }
                    if let actual = try await cloud.refresh([device]).first,
                       actual.online,
                       expected.allSatisfy({ id, value in
                           actual.controls.first(where: { $0.id == id })?.number == value
                       }) {
                        // A newer drag may have arrived during the read.
                        if pendingSliderValues[deviceID] == nil {
                            mergeDevice(actual)
                            recordEnvironment([actual])
                            confirmed = true
                        }
                        break
                    }
                    if pendingSliderValues[deviceID] != nil { break }
                    try await Task.sleep(for: .milliseconds(500))
                }
                if pendingSliderValues[deviceID] != nil { continue }
                guard confirmed else { throw CloudError.unavailable }
                if snapshot.statusMessage == "Control failed" { snapshot.statusMessage = nil }
                try publish()
                Diagnostics.event("device.slider.success", ["duration_ms": Diagnostics.milliseconds(since: started)])
                return
            }
        } catch {
            Diagnostics.event("device.slider.failed", ["error_type": Diagnostics.errorType(error)])
            if let cloudError = error as? MiCloudError, cloudError == .sessionExpired {
                handleSyncFailure(error)
            } else if signedIn, let device = snapshot.devices.first(where: { $0.id == deviceID }),
                      let actual = try? await cloud.refresh([device]).first {
                mergeDevice(actual)
            }
            deviceErrors[deviceID] = error.localizedDescription
            try? publish()
        }
    }

    func set(deviceID: String, controlID: String, value: JSONValue) async throws {
        try await executeDeviceOperation(deviceID: deviceID, controlID: controlID, value: value)
    }

    private func executeDeviceOperation(deviceID: String, controlID: String?, value: JSONValue?) async throws {
        if !signedIn { await start() }
        while !signedIn && busy { try await Task.sleep(for: .milliseconds(100)) }
        while deviceOperations[deviceID] != nil {
            try await Task.sleep(for: .milliseconds(100))
        }
        guard signedIn else { throw CloudError.login }

        deviceOperations[deviceID] = "等待控制"
        deviceErrors[deviceID] = nil
        defer { deviceOperations[deviceID] = nil }
        while busy { try await Task.sleep(for: .milliseconds(100)) }
        guard signedIn, let device = snapshot.devices.first(where: { $0.id == deviceID }),
              let control = controlID.flatMap({ id in device.controls.first { $0.id == id } }) ?? device.power,
              control.writable, controlID == nil || control.id == controlID else { throw CloudError.unknown }

        let power = control.id == device.power?.id
        let started = Date()
        Diagnostics.event("device.control.start", ["kind": device.kind, "property": control.name])
        deviceOperations[deviceID] = power
            ? (value?.boolValue.map { $0 ? "正在开启" : "正在关闭" } ?? "正在切换")
            : "正在调整"

        do {
            let requested: JSONValue
            if let value {
                requested = value
            } else {
                guard let refreshed = try await cloud.refresh([device]).first,
                      refreshed.online, let on = refreshed.power?.boolean else { throw CloudError.unknown }
                requested = .bool(!on)
                deviceOperations[deviceID] = on ? "正在关闭" : "正在开启"
            }
            try await cloud.write(control, value: requested)
            // The cloud confirms the written property before returning. Preserve
            // that confirmed value if the follow-up read is temporarily unavailable.
            var updated = device
            if let index = updated.controls.firstIndex(where: { $0.id == control.id }) {
                updated.controls[index].boolean = requested.boolValue
                updated.controls[index].number = requested.doubleValue
                updated.online = true
            }
            if let refreshed = try? await cloud.refresh([updated]).first, refreshed.online,
               let readback = refreshed.controls.first(where: { $0.id == control.id }),
               readback.boolean != nil || readback.number != nil {
                updated = refreshed
            }
            guard signedIn else { throw CloudError.login }
            mergeDevice(updated)
            recordEnvironment([updated])
            if snapshot.statusMessage == "Control failed" { snapshot.statusMessage = nil }
            try publish()
            Diagnostics.event("device.control.success", ["duration_ms": Diagnostics.milliseconds(since: started), "property": control.name])
        } catch {
            Diagnostics.event("device.control.failed", ["duration_ms": Diagnostics.milliseconds(since: started), "property": control.name,
                                                        "error_type": Diagnostics.errorType(error)])
            if signedIn, let refreshed = try? await cloud.refresh([device]).first {
                mergeDevice(refreshed)
            }
            deviceErrors[deviceID] = error.localizedDescription
            if let cloudError = error as? MiCloudError, cloudError == .sessionExpired {
                handleSyncFailure(error)
            } else {
                try? publish()
            }
            throw error
        }
    }

    private func mergeDevice(_ device: Device) {
        if let index = snapshot.devices.firstIndex(where: { $0.id == device.id }) {
            snapshot.devices[index] = device
        }
    }

    func shutdown(_ id: String) async throws {
        if !signedIn { await start() }
        while !signedIn && busy { try await Task.sleep(for: .milliseconds(100)) }
        while deviceOperations[id] != nil { try await Task.sleep(for: .milliseconds(100)) }
        guard signedIn else { throw CloudError.login }
        deviceOperations[id] = "等待控制"
        deviceErrors[id] = nil
        defer { deviceOperations[id] = nil }
        while busy { try await Task.sleep(for: .milliseconds(100)) }
        guard let device = snapshot.devices.first(where: { $0.id == id }), device.online,
              let action = device.shutdownAction else { throw CloudError.unknown }

        deviceOperations[id] = "正在关机"
        let started = Date()
        Diagnostics.event("device.shutdown.start", ["kind": device.kind])
        do {
            try await cloud.shutdown(action)
            deviceOperations[id] = "已发送关机"
            try? await Task.sleep(for: .seconds(1))
            if signedIn, let refreshed = try? await cloud.refresh([device]).first {
                mergeDevice(refreshed)
                try publish()
            }
            Diagnostics.event("device.shutdown.success", ["duration_ms": Diagnostics.milliseconds(since: started)])
        } catch {
            Diagnostics.event("device.shutdown.failed", ["duration_ms": Diagnostics.milliseconds(since: started), "error_type": Diagnostics.errorType(error)])
            deviceErrors[id] = error.localizedDescription
            if let cloudError = error as? MiCloudError, cloudError == .sessionExpired {
                handleSyncFailure(error)
            }
            throw error
        }
    }

    func setPower(_ id: String, on: Bool) async throws {
        if !signedIn { await start() }
        while !signedIn && busy { try await Task.sleep(for: .milliseconds(100)) }
        if !on, let device = snapshot.devices.first(where: { $0.id == id }),
           device.power?.writable != true, device.shutdownAction != nil {
            try await shutdown(id)
        } else {
            try await executeDeviceOperation(deviceID: id, controlID: nil, value: .bool(on))
        }
    }

    func toggle(_ id: String) async throws {
        try await executeDeviceOperation(deviceID: id, controlID: nil, value: nil)
    }
}
