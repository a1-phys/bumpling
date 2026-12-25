import Foundation
import ServiceManagement

struct Settings {
    /// Starts without showing the plan first. Risky steps still ask.
    var skipsReview: Bool {
        get { UserDefaults.standard.bool(forKey: "skipsReview") }
        nonmutating set { UserDefaults.standard.set(newValue, forKey: "skipsReview") }
    }

    var asksEveryStep: Bool {
        get { UserDefaults.standard.bool(forKey: "asksEveryStep") }
        nonmutating set { UserDefaults.standard.set(newValue, forKey: "asksEveryStep") }
    }

    var opensAtLogin: Bool { SMAppService.mainApp.status == .enabled }

    func setOpensAtLogin(_ on: Bool) throws {
        if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
    }
}
