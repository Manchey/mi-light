import Foundation
import XCTest

final class ModelTests: XCTestCase {
    private func device(_ id: String, kind: String = "light", writable: Bool = true, state: Bool? = nil) -> Device {
        Device(id: id, name: "Example \(id)", home: "Demo home", room: "Demo room", kind: kind, online: state != nil,
               controls: [Control(did: id, siid: 2, piid: 1, name: "on", title: "Power", writable: writable, boolean: state)])
    }

    func testFavoritesAreOrderedAndMissingDevicesAreIgnored() {
        let first = device("one", state: false)
        let second = device("two", kind: "air-conditioner", state: true)
        let snapshot = Snapshot(devices: [first, second], favorites: ["two", "missing", "one"], updated: .distantPast)
        XCTAssertEqual(snapshot.widgetDevices.map(\.id), ["two", "one"])
    }

    func testDefaultWidgetOnlyShowsWritableLights() {
        let snapshot = Snapshot(devices: [
            device("plug", kind: "outlet", state: true),
            device("read-only", writable: false, state: true),
            device("lamp", state: false),
        ], favorites: [], updated: .distantPast)
        XCTAssertEqual(snapshot.widgetDevices.map(\.id), ["lamp"])
    }

    func testSnapshotRoundTripPreservesUnknownAndOffStates() throws {
        let unknown = device("unknown")
        let off = device("off", state: false)
        let snapshot = Snapshot(devices: [unknown, off], favorites: ["off"], updated: Date(timeIntervalSince1970: 1), statusMessage: "Refresh failed")
        let encoded = try JSONEncoder().encode(snapshot)
        let decoded = try JSONDecoder().decode(Snapshot.self, from: encoded)
        XCTAssertEqual(decoded.devices, snapshot.devices)
        XCTAssertNil(decoded.devices.first?.power?.boolean)
        XCTAssertEqual(decoded.devices.last?.power?.boolean, false)
        XCTAssertEqual(decoded.statusMessage, snapshot.statusMessage)
        XCTAssertEqual(decoded.favorites, snapshot.favorites)
    }

    func testOldSnapshotsDecodeWithoutStatusMessage() throws {
        let data = Data(#"{"devices":[],"favorites":[],"updated":0}"#.utf8)
        let decoded = try JSONDecoder().decode(Snapshot.self, from: data)
        XCTAssertNil(decoded.statusMessage)
    }
}
