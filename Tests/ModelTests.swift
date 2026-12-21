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

    func testCustomScenePlanWorksAcrossRoomsWithMixedPowerStates() {
        var lamp = device("lamp", state: false)
        lamp.room = "Study"
        var plug = device("plug", state: true)
        plug.room = "Bedroom"
        let offline = device("offline")
        let snapshot = Snapshot(devices: [lamp, plug, offline], favorites: [], updated: .distantPast)
        let scene = CustomScene(name: "Example", actions: [
            .init(deviceID: "lamp", on: true), .init(deviceID: "plug", on: false),
            .init(deviceID: "offline", on: true)
        ])
        let plan = scene.plan(in: snapshot)
        XCTAssertEqual(plan.pending.map(\.deviceID), ["lamp", "plug"])
        XCTAssertEqual(plan.pending.map(\.on), [true, false])
        XCTAssertEqual(plan.unavailable, 1)
    }

    func testSceneCanShutDownActionOnlyTelevisionWithoutInventingTurnOn() {
        var television = device("tv", kind: "television")
        television.online = true
        television.controls = [
            Control(did: "tv", siid: 3, piid: 1, name: "volume", title: "Volume", writable: true,
                    number: 25, range: [0, 100, 1])
        ]
        television.shutdownAction = DeviceAction(did: "tv", siid: 2, aiid: 1)
        let snapshot = Snapshot(devices: [television], favorites: [], updated: .distantPast)
        let off = CustomScene(name: "Off", actions: [.init(deviceID: "tv", on: false)])
        let on = CustomScene(name: "On", actions: [.init(deviceID: "tv", on: true)])
        XCTAssertEqual(off.plan(in: snapshot).pending.map(\.deviceID), ["tv"])
        XCTAssertEqual(on.plan(in: snapshot).unavailable, 1)
        XCTAssertTrue(on.plan(in: snapshot).pending.isEmpty)
        XCTAssertNil(television.power)
    }

    func testCustomScenesAreStoredPerAccount() throws {
        let suite = "MiLight.SceneTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let scene = CustomScene(name: "Example", actions: [.init(deviceID: "lamp", on: true)])
        try CustomSceneStore.save([scene], scope: "account-a", defaults: defaults)
        XCTAssertEqual(CustomSceneStore.load(scope: "account-a", defaults: defaults), [scene])
        XCTAssertTrue(CustomSceneStore.load(scope: "account-b", defaults: defaults).isEmpty)
    }

    func testEnvironmentHistorySamplesEveryFiveMinutesAndPrunesOldData() {
        var sensor = device("sensor", state: true)
        sensor.controls = [Control(did: "sensor", siid: 2, piid: 1, name: "temperature",
                                   title: "Temperature", writable: false, number: 21)]
        var history = EnvironmentHistory()
        let now = Date(timeIntervalSince1970: 1_000_000)
        XCTAssertTrue(history.record([sensor], at: now))
        XCTAssertFalse(history.record([sensor], at: now.addingTimeInterval(60)))
        sensor.controls[0].number = 22
        XCTAssertTrue(history.record([sensor], at: now.addingTimeInterval(300)))
        XCTAssertEqual(history.samples(device: sensor, control: sensor.controls[0], since: now).map(\.value), [21, 22])
        let interrupted = [EnvironmentSample(date: now, value: 21), .init(date: now.addingTimeInterval(300), value: 22),
                           .init(date: now.addingTimeInterval(3600), value: 23)]
        XCTAssertEqual(EnvironmentHistory.segments(interrupted).map(\.count), [2, 1])
        XCTAssertTrue(history.record([sensor], at: now.addingTimeInterval(EnvironmentHistory.retention + 301)))
        XCTAssertEqual(history.samples(device: sensor, control: sensor.controls[0], since: now).map(\.value), [22])
    }

    func testDuplicateDeviceNamesIncludeTheirLocation() {
        var study = device("study", state: true)
        study.name = "灯"
        study.room = "书房"
        var bedroom = device("bedroom", state: false)
        bedroom.name = "灯"
        bedroom.room = "卧室"
        let unique = device("unique", state: false)
        let snapshot = Snapshot(devices: [study, bedroom, unique], favorites: [], updated: .distantPast)
        XCTAssertEqual(snapshot.displayName(study), "书房 · 灯")
        XCTAssertEqual(snapshot.displayName(bedroom), "卧室 · 灯")
        XCTAssertEqual(snapshot.displayName(unique), unique.name)
        XCTAssertEqual(snapshot.devices[0].name, "灯")
        var otherHome = study
        otherHome.id = "other-home"
        otherHome.home = "另一个家"
        let multipleHomes = Snapshot(devices: [study, otherHome], favorites: [], updated: .distantPast)
        XCTAssertEqual(multipleHomes.displayName(otherHome), "另一个家 · 书房 · 灯")
    }

    func testWidgetSelectionIsIndependentAndOrdered() {
        let first = device("one", state: false)
        let second = device("two", kind: "air-conditioner", state: true)
        let snapshot = Snapshot(devices: [first, second], favorites: ["one"], updated: .distantPast)
        XCTAssertEqual(snapshot.widgetDevices(selectedIDs: ["two", "missing", "one", "two"]).map(\.id), ["two", "one"])
        XCTAssertEqual(snapshot.widgetDevices(selectedIDs: ["missing"]).map(\.id), [])
        XCTAssertEqual(snapshot.widgetDevices(selectedIDs: []).map(\.id), ["one"])
    }

    func testDeviceControlsPrioritizeCommonPropertiesWithoutLosingOthers() {
        var lamp = device("lamp", state: true)
        lamp.controls += [
            Control(did: "lamp", siid: 2, piid: 2, name: "fan-level", title: "Other", writable: true),
            Control(did: "lamp", siid: 2, piid: 3, name: "color-temperature", title: "Color", writable: true),
            Control(did: "lamp", siid: 2, piid: 4, name: "brightness", title: "Brightness", writable: true)
        ]
        XCTAssertEqual(lamp.presentationControls.map(\.name), ["brightness", "color-temperature", "fan-level"])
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
