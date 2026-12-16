import AppKit

/// Opens Claude Code and Claude Desktop for a profile.
///
/// Only touches the profile's own folders and a small launch script in
/// ~/.config/claude-switch/launch. Nothing belonging to other apps.
@MainActor
enum Launcher {
    struct Failure: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    // MARK: Claude Code

    /// Opens a new terminal window running `claude` with this profile's
    /// CLAUDE_CONFIG_DIR. When Claude Code exits, the window stays open on a
    /// normal shell.
    static func openCode(_ profile: Profile, terminalID: String) throws {
        try FileManager.default.createDirectory(
            atPath: profile.codeDir, withIntermediateDirectories: true)
        let script = try writeScript(for: profile)

        guard let appURL = AppIcon.url(for: terminalID) else {
            throw Failure(message: "The selected terminal app isn't installed.")
        }

        let config = NSWorkspace.OpenConfiguration()
        // Hand terminals a command, not the script's path: macOS passes file
        // paths in an app's arguments to it as files to open, which made
        // Ghostty ask "Allow Ghostty to execute …?" on every click.
        let command = ["/bin/bash", "-c", "exec /bin/bash \(shellQuote(script.path))"]
        switch terminalID {
        case "com.mitchellh.ghostty", "org.alacritty":
            // A new instance whose window runs the script.
            config.createsNewApplicationInstance = true
            config.arguments = ["-e"] + command
            NSWorkspace.shared.openApplication(at: appURL, configuration: config, completionHandler: reportFailure)
        case "net.kovidgoyal.kitty":
            config.createsNewApplicationInstance = true
            config.arguments = command
            NSWorkspace.shared.openApplication(at: appURL, configuration: config, completionHandler: reportFailure)
        default:
            // Terminal, iTerm and Warp run a .command file in a new window.
            NSWorkspace.shared.open([script], withApplicationAt: appURL, configuration: config,
                                    completionHandler: reportFailure)
        }
    }

    private static func writeScript(for profile: Profile) throws -> URL {
        let dir = ProfileStore.configDir.appendingPathComponent("launch")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("claude-\(profile.name.slug).command")

        let script = """
        #!/bin/bash
        # Written by Claude Switch: opens Claude Code as "\(profile.name)".
        printf '\\033]0;Claude Code · %s\\007' \(shellQuote(profile.name))
        \(configLine(for: profile.codeDir))
        # Start in the profile's folder (made if missing), or home as a fallback.
        mkdir -p \(shellQuote(profile.startDir)) 2>/dev/null
        cd \(shellQuote(profile.startDir)) 2>/dev/null || cd "$HOME"
        # A login shell, so PATH includes wherever claude is installed.
        "${SHELL:-/bin/zsh}" -l -c claude
        exec "${SHELL:-/bin/zsh}" -l

        """
        try script.write(to: url, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        return url
    }

    // MARK: Claude Desktop

    /// Opens Claude Desktop on this profile's data folder. If that profile's
    /// window is already open, Claude brings it forward instead.
    static func openDesktop(_ profile: Profile) throws {
        guard let appURL = AppIcon.url(for: AppIcon.claudeBundleID) else {
            throw Failure(message: "Claude Desktop isn't installed.")
        }
        try FileManager.default.createDirectory(
            atPath: profile.desktopDir, withIntermediateDirectories: true)
        // Always pass the folder, even for the default one, so the right
        // account opens when another profile's Claude is already running.
        let config = NSWorkspace.OpenConfiguration()
        config.createsNewApplicationInstance = true
        config.arguments = ["--user-data-dir=\(profile.desktopDir)"]
        NSWorkspace.shared.openApplication(at: appURL, configuration: config, completionHandler: reportFailure)
    }

    // MARK: Helpers

    /// Opening happens in the background; show an alert only if it fails.
    private nonisolated static let reportFailure: @Sendable (NSRunningApplication?, Error?) -> Void = { _, error in
        guard let error else { return }
        let message = error.localizedDescription
        Task { @MainActor in showError(Failure(message: message)) }
    }

    /// Claude Code keeps the sign-in for its default folder (~/.claude)
    /// separate from any folder set with CLAUDE_CONFIG_DIR, even if that's
    /// ~/.claude itself. So for the default folder, leave the variable unset.
    private static func configLine(for codeDir: String) -> String {
        let defaultDir = ProfileStore.home + "/.claude"
        if (codeDir as NSString).standardizingPath == defaultDir {
            return "unset CLAUDE_CONFIG_DIR"
        }
        return "export CLAUDE_CONFIG_DIR=\(shellQuote(codeDir))"
    }

    private static func shellQuote(_ s: String) -> String {
        "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    static func showError(_ error: Error) {
        let alert = NSAlert()
        alert.messageText = "Claude Switch couldn't open that"
        alert.informativeText = error.localizedDescription
        alert.alertStyle = .warning
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }
}
