import Foundation
import OSLog
import Darwin
#if !WIDGET
import AppKit
#endif

/// Locally retained, bounded diagnostic events. Callers supply only non-sensitive
/// categories, counts, durations and ephemeral request identifiers.
enum Diagnostics {
    private static let queue = DispatchQueue(label: "com.milight.diagnostics", qos: .utility)
    private static let logger = Logger(subsystem: "com.milight.app", category: "diagnostics")
    private static let maxBytes = 1_048_576
    private static let backupCount = 3

    private static var role: String? {
        switch Bundle.main.bundleIdentifier {
        case "com.milight.app": "app"
        case "com.milight.app.widget": "widget"
        case "com.milight.app.controls": "controls"
        default: nil
        }
    }

    static var directory: URL {
        #if DEBUG
        if let override = ProcessInfo.processInfo.environment["MILIGHT_DIAGNOSTICS_TEST_DIR"],
           !override.isEmpty {
            return URL(fileURLWithPath: override, isDirectory: true)
        }
        #endif
        let base = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.com.milight.shared")
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/MiLight")
        return base.appendingPathComponent("Diagnostics", isDirectory: true)
    }

    struct Entry: Codable {
        var time: Date
        var process: String
        var pid: Int32
        var event: String
        var fields: [String: String]
    }

    static func event(_ name: String, _ fields: [String: String] = [:]) {
        guard let role else { return }
        let entry = Entry(time: Date(), process: role, pid: getpid(), event: name, fields: fields)
        queue.async {
            do { try append(entry) }
            catch { logger.error("Local diagnostic log write failed") }
        }
    }

    static func errorType(_ error: any Error) -> String { String(reflecting: type(of: error)) }

    static func milliseconds(since start: Date) -> String {
        String(Int(max(0, Date().timeIntervalSince(start)) * 1000))
    }

    static func prepareDirectory() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
    }

    private static func append(_ entry: Entry) throws {
        try prepareDirectory()
        let fm = FileManager.default
        let lockURL = directory.appendingPathComponent("\(entry.process).lock")
        let descriptor = open(lockURL.path, O_CREAT | O_RDWR, 0o600)
        guard descriptor >= 0 else { throw CocoaError(.fileWriteUnknown) }
        defer { close(descriptor) }
        // Different extension processes can append to the same role's file.
        guard flock(descriptor, LOCK_EX) == 0 else { throw CocoaError(.fileWriteUnknown) }
        defer { flock(descriptor, LOCK_UN) }

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        var data = try encoder.encode(entry)
        data.append(0x0a)
        let active = directory.appendingPathComponent("\(entry.process).jsonl")
        let size = (try? fm.attributesOfItem(atPath: active.path)[.size] as? NSNumber)?.intValue ?? 0
        if size + data.count > maxBytes {
            let oldest = directory.appendingPathComponent("\(entry.process).\(backupCount).jsonl")
            if fm.fileExists(atPath: oldest.path) { try fm.removeItem(at: oldest) }
            for number in stride(from: backupCount - 1, through: 1, by: -1) {
                let source = directory.appendingPathComponent("\(entry.process).\(number).jsonl")
                let destination = directory.appendingPathComponent("\(entry.process).\(number + 1).jsonl")
                if fm.fileExists(atPath: source.path) { try fm.moveItem(at: source, to: destination) }
            }
            if fm.fileExists(atPath: active.path) {
                try fm.moveItem(at: active, to: directory.appendingPathComponent("\(entry.process).1.jsonl"))
            }
        }
        if !fm.fileExists(atPath: active.path) {
            _ = fm.createFile(atPath: active.path, contents: nil, attributes: [.posixPermissions: 0o600])
        }
        let handle = try FileHandle(forWritingTo: active)
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: data)
    }

    #if !WIDGET
    @MainActor static func revealDirectory() {
        do {
            try prepareDirectory()
            NSWorkspace.shared.open(directory)
        } catch { logger.error("Unable to open diagnostic directory") }
    }
    #endif
}
