import Foundation
import Dispatch
import Darwin

/// Checks main-queue progress from a separate queue, so a blocked main thread
/// can still leave a diagnostic record and a short process sample.
final class HangWatchdog: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.milight.hang-watchdog", qos: .utility)
    private var timer: DispatchSourceTimer?
    private var pendingSince: DispatchTime?
    private var stalled = false
    private var sampler: Process?

    func start() {
        queue.async {
            guard self.timer == nil else { return }
            let timer = DispatchSource.makeTimerSource(queue: self.queue)
            timer.schedule(deadline: .now() + .seconds(2), repeating: .seconds(2))
            timer.setEventHandler { [weak self] in self?.tick() }
            self.timer = timer
            timer.resume()
        }
    }

    func stop() {
        queue.async {
            self.timer?.cancel()
            self.timer = nil
        }
    }

    private func tick() {
        if let pendingSince {
            let elapsed = Double(DispatchTime.now().uptimeNanoseconds - pendingSince.uptimeNanoseconds) / 1_000_000_000
            if elapsed >= 8, !stalled {
                stalled = true
                Diagnostics.event("main_thread.stalled", ["seconds": String(Int(elapsed))])
                captureSample()
            }
            return
        }
        pendingSince = .now()
        DispatchQueue.main.async { [weak self] in
            self?.queue.async { [weak self] in
                guard let self else { return }
                if self.stalled, let since = self.pendingSince {
                    let elapsed = Double(DispatchTime.now().uptimeNanoseconds - since.uptimeNanoseconds) / 1_000_000_000
                    Diagnostics.event("main_thread.recovered", ["seconds": String(Int(elapsed))])
                }
                self.pendingSince = nil
                self.stalled = false
            }
        }
    }

    private func captureSample() {
        guard sampler == nil else { return }
        do {
            try Diagnostics.prepareDirectory()
            let fm = FileManager.default
            let files = try fm.contentsOfDirectory(at: Diagnostics.directory, includingPropertiesForKeys: [.contentModificationDateKey])
                .filter { $0.lastPathComponent.hasPrefix("hang-") && $0.pathExtension == "txt" }
                .sorted {
                    let lhs = (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                    let rhs = (try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                    return lhs < rhs
                }
            for file in files.prefix(max(0, files.count - 2)) { try? fm.removeItem(at: file) }
            let url = Diagnostics.directory.appendingPathComponent("hang-\(UUID().uuidString).txt")
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/sample")
            process.arguments = [String(getpid()), "2", "10", "-file", url.path]
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            process.terminationHandler = { [weak self] process in
                let status = process.terminationStatus
                try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
                Diagnostics.event("main_thread.sample", ["status": String(status)])
                self?.queue.async { [weak self] in self?.sampler = nil }
            }
            sampler = process
            try process.run()
        } catch {
            sampler = nil
            Diagnostics.event("main_thread.sample_failed", ["error_type": Diagnostics.errorType(error)])
        }
    }
}
