import XCTest
import AppIntents

final class IntentTests: XCTestCase {
    func testWidgetActionsDoNotOpenApp() {
        XCTAssertFalse(ToggleDeviceIntent.openAppWhenRun)
        XCTAssertFalse(SetDevicePowerIntent.openAppWhenRun)
        if #available(macOS 26.0, *) {
            XCTAssertEqual(ToggleDeviceIntent.supportedModes, .background)
            XCTAssertEqual(SetDevicePowerIntent.supportedModes, .background)
        }
    }
}
