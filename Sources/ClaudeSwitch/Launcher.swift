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

        switch terminalID {
        case "com.mitchellh.ghostty", "org.alacritty":
            try run("/usr/bin/open", ["-na", appURL.path, "--args", "-e", "/bin/bash", script.path])
        case "net.kovidgoyal.kitty":
            try run("/usr/bin/open", ["-na", appURL.path, "--args", "/bin/bash", script.path])
        default:
            // Terminal, iTerm and Warp run a .command file in a new window.
            try run("/usr/bin/open", ["-a", appURL.path, script.path])
        }
    }

    private static func writeScript(for profile: Profile) throws -> URL {
        let dir = ProfileStore.configDir.appendingPathComponent("launch")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let safeName = profile.name.lowercased()
            .map { $0.isLetter || $0.isNumber ? $0 : "-" }
        let url = dir.appendingPathComponent("claude-\(String(safeName)).command")

        let script = """
        #!/bin/bash
        # Written by Claude Switch: opens Claude Code as "\(profile.name)".
        printf '\\033]0;Claude Code · %s\\007' \(shellQuote(profile.name))
        export CLAUDE_CONFIG_DIR=\(shellQuote(profile.codeDir))
        cd "$HOME"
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
        try run("/usr/bin/open", ["-n", "-a", appURL.path, "--args", "--user-data-dir=\(profile.desktopDir)"])
    }

    // MARK: Helpers

    private static func run(_ tool: String, _ args: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = args
        let errPipe = Pipe()
        process.standardError = errPipe
        try process.run()
        process.waitUntilExit()
        if process.terminationStatus != 0 {
            let err = String(data: errPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            throw Failure(message: err.isEmpty ? "Couldn't open the app." : err)
        }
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
