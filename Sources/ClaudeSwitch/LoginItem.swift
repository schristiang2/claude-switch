import ServiceManagement

/// Open at login, through macOS's own login items (System Settings →
/// General → Login Items). Registers whichever copy of the app is running,
/// so run it from /Applications before turning this on.
enum LoginItem {
    enum State {
        case on, off
        /// Registered, but the user turned it off in System Settings.
        case needsApproval
    }

    static var state: State {
        switch SMAppService.mainApp.status {
        case .enabled: .on
        case .requiresApproval: .needsApproval
        default: .off
        }
    }

    static func set(_ enabled: Bool) throws {
        if enabled {
            try SMAppService.mainApp.register()
        } else {
            try SMAppService.mainApp.unregister()
        }
    }

    static func openSystemSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }
}
