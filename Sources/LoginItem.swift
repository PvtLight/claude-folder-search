import ServiceManagement

// Starting with the Mac. macOS keeps this setting, and also shows it under System Settings > General > Login Items.
enum LoginItem {
    static var isOn: Bool { SMAppService.mainApp.status == .enabled }

    static func set(_ on: Bool) throws {
        if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
    }

    static func command(_ word: String?) -> Int32 {
        do {
            if word == "on" { try set(true) }
            if word == "off" { try set(false) }
        } catch { print("Could not change it: \(error.localizedDescription)"); return 1 }
        switch SMAppService.mainApp.status {
        case .enabled: print("Starts at login: on")
        case .requiresApproval: print("Starts at login: waiting for your OK in System Settings > General > Login Items")
        default: print("Starts at login: off")
        }
        return 0
    }
}
