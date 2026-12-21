import Foundation
import Observation

/// Presentation settings are independent of the cloud session. Hiding the
/// status item must never stop the menu-bar agent or its WidgetKit bridge.
@MainActor @Observable
final class PresentationSettings {
    static let shared = PresentationSettings()
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored var onVisibilityChanged: ((Bool) -> Void)?

    var menuBarVisible: Bool {
        didSet {
            guard oldValue != menuBarVisible else { return }
            defaults.set(menuBarVisible, forKey: "miLight.menuBarVisible")
            onVisibilityChanged?(menuBarVisible)
        }
    }

    var clickOpensWindow: Bool {
        didSet { defaults.set(clickOpensWindow, forKey: "miLight.clickOpensWindow") }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        menuBarVisible = defaults.object(forKey: "miLight.menuBarVisible") as? Bool ?? true
        clickOpensWindow = defaults.object(forKey: "miLight.clickOpensWindow") as? Bool ?? false
    }
}
