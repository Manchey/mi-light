import Foundation
import XCTest

final class PowerBridgeTests: XCTestCase {
    func testSubmitWaitsForAcknowledgementAndRemovesFiles() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let bridge = PowerBridge(directory: directory)

        try await bridge.submit(deviceID: "test-device", on: true) {
            let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            let file = try XCTUnwrap(files.first { $0.pathExtension == "request" })
            let request = try JSONDecoder().decode(PowerRequest.self, from: Data(contentsOf: file))
            XCTAssertEqual(request.deviceID, "test-device")
            XCTAssertEqual(request.on, true)
            try bridge.write(PowerResponse(error: nil), to: bridge.responseURL(request.id))
        }
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: directory.path).isEmpty)
    }

    func testCloudFailureIsReportedBackToWidget() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let bridge = PowerBridge(directory: directory)

        do {
            try await bridge.submit(deviceID: "test-device", on: false) {
                let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
                let file = try XCTUnwrap(files.first { $0.pathExtension == "request" })
                let request = try JSONDecoder().decode(PowerRequest.self, from: Data(contentsOf: file))
                try bridge.write(PowerResponse(error: "Device offline"), to: bridge.responseURL(request.id))
            }
            XCTFail("Expected a control failure")
        } catch let error as PowerBridgeError {
            XCTAssertEqual(error.localizedDescription, "Device offline")
        }
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: directory.path).isEmpty)
    }
}
