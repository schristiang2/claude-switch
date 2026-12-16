import AppKit
import Observation
import SwiftUI

// Profiles live in ~/.config/claude-switch/profiles.tsv, one per line:
//
//   name <TAB> Claude Code folder <TAB> Claude Desktop folder [<TAB> color [<TAB> start folder]]
//
// Color is a preset name such as "ocean", or a hex color such as "#FF6A00".
// Start folder is where Claude Code opens (default ~/Developer).

enum ProfileColor: String, CaseIterable, Identifiable {
    case ocean, ink, ember, moss, grape, sand

    var id: String { rawValue }

    var color: Color {
        switch self {
        case .ocean: Color(red: 0.20, green: 0.48, blue: 0.96)
        case .ink: Color(white: 0.28)
        case .ember: Color(red: 0.85, green: 0.42, blue: 0.27)
        case .moss: Color(red: 0.30, green: 0.62, blue: 0.38)
        case .grape: Color(red: 0.55, green: 0.38, blue: 0.86)
        case .sand: Color(red: 0.78, green: 0.65, blue: 0.42)
        }
    }
}

struct Profile: Identifiable, Hashable {
    let id = UUID()
    var name: String
    var color: ProfileColor
    /// Set when the user picks any color from the system color picker;
    /// overrides the preset.
    var customColor: Color?
    /// Absolute paths.
    var codeDir: String
    var desktopDir: String
    /// Where Claude Code starts. Not the home folder: Claude Code asks to
    /// trust the home folder on every launch, but remembers other folders.
    var startDir: String = ProfileStore.defaultStartDir

    var tint: Color { customColor ?? color.color }

    var codeDirDisplay: String { (codeDir as NSString).abbreviatingWithTildeInPath }
    var desktopDirDisplay: String { (desktopDir as NSString).abbreviatingWithTildeInPath }
}

struct TerminalApp: Identifiable, Hashable {
    let id: String // bundle identifier
    let name: String

    static let known: [TerminalApp] = [
        .init(id: "com.apple.Terminal", name: "Terminal"),
        .init(id: "com.mitchellh.ghostty", name: "Ghostty"),
        .init(id: "com.googlecode.iterm2", name: "iTerm"),
        .init(id: "dev.warp.Warp-Stable", name: "Warp"),
        .init(id: "net.kovidgoyal.kitty", name: "kitty"),
        .init(id: "org.alacritty", name: "Alacritty"),
    ]

    var isInstalled: Bool { AppIcon.url(for: id) != nil }
}

@Observable
final class ProfileStore {
    static let configDir = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".config/claude-switch")
    static let profilesFile = configDir.appendingPathComponent("profiles.tsv")
    static let home = FileManager.default.homeDirectoryForCurrentUser.path
    static let defaultDesktopDir = home + "/Library/Application Support/Claude"
    static let defaultStartDir = home + "/Developer"

    /// Saved to profiles.tsv on every change (add, edit, reorder, delete).
    var profiles: [Profile] = [] {
        didSet { if loaded { save() } }
    }
    var terminalID: String {
        didSet { UserDefaults.standard.set(terminalID, forKey: "terminalID") }
    }
    let terminals: [TerminalApp]

    // Open at login, through macOS login items (see LoginItem).
    // Read when Settings opens, not at launch.
    var loginState = LoginItem.State.off
    var loginError: String?
    var saveError: String?

    private var loaded = false

    init() {
        let installed = TerminalApp.known.filter(\.isInstalled)
        terminals = installed
        let saved = UserDefaults.standard.string(forKey: "terminalID")
        terminalID = installed.first(where: { $0.id == saved })?.id
            ?? installed.first(where: { $0.id != "com.apple.Terminal" })?.id
            ?? "com.apple.Terminal"
        profiles = Self.load()
        loaded = true
    }

    // MARK: Profiles file

    private static func load() -> [Profile] {
        guard let text = try? String(contentsOf: profilesFile, encoding: .utf8) else {
            // First launch: start empty; the first-launch search fills it in.
            return []
        }
        var result: [Profile] = []
        for line in text.split(separator: "\n", omittingEmptySubsequences: true) {
            if line.hasPrefix("#") { continue }
            let cols = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            guard cols.count >= 2, !cols[0].isEmpty else { continue }
            var profile = Profile(
                name: cols[0],
                color: ProfileColor.allCases[result.count % ProfileColor.allCases.count],
                codeDir: expand(cols[1]),
                desktopDir: cols.count > 2 && !cols[2].isEmpty ? expand(cols[2]) : defaultDesktopDir
            )
            if cols.count > 3 {
                let value = cols[3].trimmingCharacters(in: .whitespaces)
                if let preset = ProfileColor(rawValue: value) {
                    profile.color = preset
                } else if let custom = Color(hex: value) {
                    profile.customColor = custom
                }
            }
            if cols.count > 4, !cols[4].isEmpty {
                profile.startDir = expand(cols[4])
            }
            result.append(profile)
        }
        return result
    }

    private func save() {
        var lines = ["# name\tclaude code config folder\tclaude desktop data folder\tcolor\tstart folder"]
        for p in profiles {
            let color = p.customColor.flatMap(\.hex) ?? p.color.rawValue
            let clean = { (s: String) in s.replacingOccurrences(of: "\t", with: " ")
                .replacingOccurrences(of: "\n", with: " ") }
            lines.append([clean(p.name), clean(p.codeDir), clean(p.desktopDir), color, clean(p.startDir)]
                .joined(separator: "\t"))
        }
        do {
            try FileManager.default.createDirectory(at: Self.configDir, withIntermediateDirectories: true)
            try (lines.joined(separator: "\n") + "\n")
                .write(to: Self.profilesFile, atomically: true, encoding: .utf8)
            saveError = nil
        } catch {
            saveError = "Couldn't save profiles: \(error.localizedDescription)"
        }
    }

    private static func expand(_ path: String) -> String {
        (path as NSString).expandingTildeInPath
    }

    /// A new profile for the editor to fill in. It's only added to the list
    /// when the user saves it.
    func newProfileDraft() -> Profile {
        var name = "New Profile"
        var n = 2
        while profiles.contains(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) {
            name = "New Profile \(n)"
            n += 1
        }
        let folders = Self.defaultFolders(for: name)
        let color = ProfileColor.allCases[profiles.count % ProfileColor.allCases.count]
        return Profile(name: name, color: color, codeDir: folders.code, desktopDir: folders.desktop)
    }

    /// Where a profile's folders go by default: ~/.claude-<name> and
    /// ~/Library/Application Support/Claude-<Name>.
    static func defaultFolders(for name: String) -> (code: String, desktop: String) {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        let desktopName = trimmed.replacingOccurrences(of: "/", with: "-")
        return (home + "/.claude-\(trimmed.slug)", home + "/Library/Application Support/Claude-\(desktopName)")
    }

    // MARK: Open at login

    func setOpenAtLogin(_ enabled: Bool) {
        do {
            try LoginItem.set(enabled)
            loginError = nil
        } catch {
            loginError = error.localizedDescription
        }
        loginState = LoginItem.state
    }

    func refreshLoginState() {
        loginState = LoginItem.state
    }
}

extension String {
    /// Lowercase, with anything but letters and numbers as dashes:
    /// "Side Project" → "side-project".
    var slug: String {
        lowercased().map { $0.isLetter || $0.isNumber ? String($0) : "-" }.joined()
    }
}

extension Color {
    init?(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let v = UInt32(s, radix: 16) else { return nil }
        self.init(red: Double((v >> 16) & 0xFF) / 255,
                  green: Double((v >> 8) & 0xFF) / 255,
                  blue: Double(v & 0xFF) / 255)
    }

    var hex: String? {
        guard let c = NSColor(self).usingColorSpace(.sRGB) else { return nil }
        return String(format: "#%02X%02X%02X",
                      Int((c.redComponent * 255).rounded()),
                      Int((c.greenComponent * 255).rounded()),
                      Int((c.blueComponent * 255).rounded()))
    }
}

enum AppIcon {
    static let claudeBundleID = "com.anthropic.claudefordesktop"

    // Looked up once and reused, instead of on every redraw. Cleared when
    // the panel or Settings opens, so newly installed apps still show up.
    private static var urls: [String: URL?] = [:]
    private static var images: [String: NSImage?] = [:]

    static func url(for bundleID: String) -> URL? {
        if let cached = urls[bundleID] { return cached }
        let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
        urls[bundleID] = url
        return url
    }

    /// The icon of an installed app, read from the app itself so the repo
    /// never ships anyone else's artwork.
    static func image(for bundleID: String) -> NSImage? {
        if let cached = images[bundleID] { return cached }
        let image = url(for: bundleID).map { NSWorkspace.shared.icon(forFile: $0.path) }
        images[bundleID] = image
        return image
    }

    static func clearCache() {
        urls.removeAll()
        images.removeAll()
    }
}
