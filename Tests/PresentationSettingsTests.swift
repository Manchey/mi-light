import Foundation
import XCTest

@MainActor
final class PresentationSettingsTests: XCTestCase {
    func testDefaultAndPersistedPresentation() throws {
        let suite = "MiLight.PresentationTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = PresentationSettings(defaults: defaults)
        XCTAssertTrue(settings.menuBarVisible)
        XCTAssertFalse(settings.clickOpensWindow)

        var observed: [Bool] = []
        settings.onVisibilityChanged = { observed.append($0) }
        settings.menuBarVisible = false
        settings.menuBarVisible = false
        settings.clickOpensWindow = true
        XCTAssertEqual(observed, [false])

        let restored = PresentationSettings(defaults: defaults)
        XCTAssertFalse(restored.menuBarVisible)
        XCTAssertTrue(restored.clickOpensWindow)
    }
}
