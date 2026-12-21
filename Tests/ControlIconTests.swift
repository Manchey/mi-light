import AppKit
import XCTest

final class ControlIconTests: XCTestCase {
    private func device(_ name: String, kind: String = "light", room: String = "书房") -> Device {
        Device(id: "fixture", name: name, home: "Example", room: room,
               kind: kind, online: true, controls: [])
    }

    func testCommonFixtureNamesProduceDistinctSymbols() {
        let symbols = [
            device("阅读台灯").suggestedControlIcon,
            device("显示器屏幕挂灯").suggestedControlIcon,
            device("卧室床头灯").suggestedControlIcon,
            device("吸顶灯").suggestedControlIcon,
        ]
        XCTAssertEqual(symbols, ["lamp.desk.fill", "display", "lamp.table.fill", "lamp.ceiling.fill"])
        XCTAssertEqual(Set(symbols).count, symbols.count)
    }

    func testRoomLightSwitchUsesRoomSpecificSymbol() {
        XCTAssertEqual(device("灯", kind: "switch", room: "厨房").suggestedControlIcon, "fork.knife")
        XCTAssertEqual(device("灯", kind: "switch", room: "客厅").suggestedControlIcon, "sofa.fill")
        XCTAssertEqual(device("净化器", kind: "air-purifier").suggestedControlIcon, "air.purifier.fill")
    }

    func testCustomSymbolTakesPriorityAndInvalidNamesFallBack() {
        XCTAssertEqual(ControlIconStyle.resolve(customName: "  star.fill ", selected: .deskLamp, automatic: "power"), "star.fill")
        XCTAssertEqual(ControlIconStyle.resolve(customName: "not.a.valid.symbol", selected: .deskLamp, automatic: "power"), "lamp.desk.fill")
        XCTAssertEqual(ControlIconStyle.resolve(customName: "", selected: .automatic, automatic: "display"), "display")
    }

    func testSharedSymbolOverridesLegacyControlsAndSurvivesSnapshotRoundTrip() throws {
        let lamp = device("阅读台灯")
        var snapshot = Snapshot(devices: [lamp], favorites: [], updated: .distantPast)
        XCTAssertEqual(snapshot.deviceIcon(lamp), "lamp.desk.fill")
        XCTAssertEqual(snapshot.deviceIcon(lamp, legacyStyle: .star), "star.fill")
        snapshot.deviceIcons = [lamp.id: "moon.stars.fill"]
        let decoded = try JSONDecoder().decode(Snapshot.self, from: JSONEncoder().encode(snapshot))
        XCTAssertEqual(decoded.deviceIcon(lamp), "moon.stars.fill")
        XCTAssertEqual(decoded.deviceIcon(lamp, legacyName: "star.fill", legacyStyle: .star), "moon.stars.fill")
        snapshot.deviceIcons = [lamp.id: ""]
        XCTAssertEqual(snapshot.deviceIcon(lamp, legacyStyle: .star), "lamp.desk.fill")
    }

    func testSelectableSymbolsExistOnMac() {
        XCTAssertNil(ControlIconStyle.automatic.symbol)
        XCTAssertGreaterThanOrEqual(ControlIconStyle.allCases.count, 100)
        XCTAssertEqual(Set(ControlIconStyle.allCases.compactMap(\.symbol)).count, ControlIconStyle.allCases.count - 1)
        for style in ControlIconStyle.allCases {
            if let symbol = style.symbol {
                XCTAssertNotNil(NSImage(systemSymbolName: symbol, accessibilityDescription: nil), symbol)
            }
        }
    }
}
