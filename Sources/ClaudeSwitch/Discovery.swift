import AppKit
import SwiftUI

// Finds Claude Code and Claude Desktop profiles already on this Mac, so they
// can be added in one step. Only looks at folder names and contents (and
// reads shell config for CLAUDE_CONFIG_DIR); never changes anything, and
// never reads other apps' settings.

struct FoundProfile: Identifiable {
    let id = UUID()
    var include = true
    var name: String
    var color: ProfileColor
    var customColor: Color?
    var codeDir: String?
    var desktopDir: String?

    var tint: Color { customColor ?? color.color }

    /// Missing halves get the usual default folder for the name.
    func makeProfile() -> Profile {
        let defaults = ProfileStore.defaultFolders(for: name)
        return Profile(
            name: name.trimmingCharacters(in: .whitespaces),
            color: color,
            customColor: customColor,
            codeDir: codeDir ?? defaults.code,
            desktopDir: desktopDir ?? defaults.desktop
        )
    }
}

enum Discovery {
    private static let fm = FileManager.default
    private static let home = fm.homeDirectoryForCurrentUser.path

    /// Files that show a folder really is a Claude Code config folder.
    private static let codeMarkers = [
        ".claude.json", "settings.json", ".credentials.json", "projects",
        "history.jsonl", "file-history", "todos", "backups",
    ]
    /// Files that show a folder really is a Claude Desktop data folder.
    /// (A folder with only claude_desktop_config.json isn't enough.)
    private static let desktopMarkers = [
        "Local Storage", "IndexedDB", "blob_storage", "Cache", "Preferences", "ant-did",
    ]

    /// Profiles found on disk that aren't already in `existing`.
    static func search(excluding existing: [Profile]) -> [FoundProfile] {
        let code = findCodeDirs()
        let desktop = findDesktopDirs()

        var found: [FoundProfile] = []
        var usedDesktop = Set<String>()

        // Pair by name: ~/.claude-personal ↔ Claude-Personal, ~/.claude ↔ Claude.
        for c in code {
            let match = desktop.first { $0.key == c.key && !usedDesktop.contains($0.path) }
            if let match { usedDesktop.insert(match.path) }
            found.append(FoundProfile(
                name: displayName(c.key), color: .ocean, codeDir: c.path, desktopDir: match?.path
            ))
        }
        for d in desktop where !usedDesktop.contains(d.path) {
            found.append(FoundProfile(
                name: displayName(d.key), color: .ocean, codeDir: nil, desktopDir: d.path
            ))
        }

        // Leave out anything already set up.
        let knownCode = Set(existing.map { standard($0.codeDir) })
        let knownDesktop = Set(existing.map { standard($0.desktopDir) })
        found.removeAll { f in
            (f.codeDir.map { knownCode.contains(standard($0)) } ?? false)
                || (f.desktopDir.map { knownDesktop.contains(standard($0)) } ?? false)
        }

        // Unique names (against existing profiles too) and distinct colors.
        var names = Set(existing.map { $0.name.lowercased() })
        for i in found.indices {
            var name = found[i].name
            var n = 2
            while names.contains(name.lowercased()) {
                name = "\(found[i].name) \(n)"
                n += 1
            }
            names.insert(name.lowercased())
            found[i].name = name
            found[i].color = ProfileColor.allCases[(existing.count + i) % ProfileColor.allCases.count]
        }
        return found
    }

    // MARK: Claude Code

    private static func findCodeDirs() -> [(key: String, path: String)] {
        var paths: [String] = []

        // ~/.claude and ~/.claude-*
        for name in (try? fm.contentsOfDirectory(atPath: home)) ?? []
        where name == ".claude" || name.hasPrefix(".claude-") {
            paths.append(home + "/" + name)
        }
        // ~/.claude-instances/* (a layout some tools use)
        let instances = home + "/.claude-instances"
        for name in (try? fm.contentsOfDirectory(atPath: instances)) ?? [] {
            paths.append(instances + "/" + name)
        }
        // CLAUDE_CONFIG_DIR=… in shell config, for folders kept elsewhere.
        paths += shellConfigDirs()

        var seen = Set<String>()
        return paths
            .map(standard)
            .filter { seen.insert($0).inserted }
            .filter { isDirectory($0) && contains($0, anyOf: codeMarkers) }
            .map { (key: codeKey($0), path: $0) }
            .sorted { $0.key < $1.key }
    }

    private static func shellConfigDirs() -> [String] {
        let files = [".zshrc", ".zprofile", ".zshenv", ".bashrc", ".bash_profile", ".profile",
                     ".config/fish/config.fish"]
        let pattern = try! NSRegularExpression(
            pattern: #"CLAUDE_CONFIG_DIR[= ]+["']?([^"'\s;]+)"#)
        var result: [String] = []
        for file in files {
            guard let text = try? String(contentsOfFile: home + "/" + file, encoding: .utf8) else { continue }
            let range = NSRange(text.startIndex..., in: text)
            for m in pattern.matches(in: text, range: range) {
                guard let r = Range(m.range(at: 1), in: text) else { continue }
                var path = String(text[r])
                    .replacingOccurrences(of: "${HOME}", with: home)
                    .replacingOccurrences(of: "$HOME", with: home)
                path = (path as NSString).expandingTildeInPath
                if path.hasPrefix("/") { result.append(path) }
            }
        }
        return result
    }

    /// ".claude" → "", ".claude-personal" → "personal", ".claude-instances/work" → "work".
    private static func codeKey(_ path: String) -> String {
        let name = (path as NSString).lastPathComponent
        if name == ".claude" { return "" }
        if name.hasPrefix(".claude-") { return normalize(String(name.dropFirst(8))) }
        return normalize(name.hasPrefix(".") ? String(name.dropFirst()) : name)
    }

    // MARK: Claude Desktop

    private static func findDesktopDirs() -> [(key: String, path: String)] {
        let support = home + "/Library/Application Support"
        return ((try? fm.contentsOfDirectory(atPath: support)) ?? [])
            .filter { $0 == "Claude" || $0.hasPrefix("Claude-") }
            .map { support + "/" + $0 }
            .filter { isDirectory($0) && contains($0, anyOf: desktopMarkers) }
            .map { path in
                let name = (path as NSString).lastPathComponent
                let key = name == "Claude" ? "" : normalize(String(name.dropFirst(7)))
                return (key: key, path: path)
            }
            .sorted { $0.key < $1.key }
    }

    // MARK: Helpers

    private static func displayName(_ key: String) -> String {
        if key.isEmpty { return "Default" }
        return key.split(separator: "-").map { $0.prefix(1).uppercased() + $0.dropFirst() }
            .joined(separator: " ")
    }

    /// Lowercase, with spaces/underscores as dashes, for matching names.
    private static func normalize(_ s: String) -> String {
        s.lowercased().map { $0.isLetter || $0.isNumber ? String($0) : "-" }.joined()
    }

    private static func standard(_ path: String) -> String {
        ((path as NSString).expandingTildeInPath as NSString).standardizingPath
    }

    private static func isDirectory(_ path: String) -> Bool {
        var dir: ObjCBool = false
        return fm.fileExists(atPath: path, isDirectory: &dir) && dir.boolValue
    }

    private static func contains(_ dir: String, anyOf names: [String]) -> Bool {
        names.contains { fm.fileExists(atPath: dir + "/" + $0) }
    }
}

// MARK: - Window

struct DiscoveryView: View {
    @State var found: [FoundProfile]
    let onAdd: ([Profile]) -> Void
    let onClose: () -> Void

    private var selectedCount: Int {
        found.filter { $0.include && !$0.name.trimmingCharacters(in: .whitespaces).isEmpty }.count
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: found.isEmpty ? "checkmark.circle" : "magnifyingglass")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 40, height: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(found.isEmpty ? "Nothing new found" : "Found Claude on this Mac")
                        .font(.title3.weight(.semibold))
                    Text(found.isEmpty
                         ? "Every Claude profile on this Mac is already in Claude Switch."
                         : "Choose which to add. You can rename them and change colors now or later.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding([.horizontal, .top], 20)
            .padding(.bottom, found.isEmpty ? 16 : 4)

            if !found.isEmpty {
                Form {
                    ForEach($found) { $item in
                        FoundRow(item: $item)
                    }
                }
                .formStyle(.grouped)
                .scrollDisabled(found.count <= 4)
            }

            HStack {
                Spacer()
                if found.isEmpty {
                    Button("OK") { onClose() }
                        .keyboardShortcut(.defaultAction)
                } else {
                    Button("Not Now") { onClose() }
                        .keyboardShortcut(.cancelAction)
                    Button(selectedCount == 1 ? "Add Profile" : "Add \(selectedCount) Profiles") {
                        onAdd(found
                            .filter { $0.include && !$0.name.trimmingCharacters(in: .whitespaces).isEmpty }
                            .map { $0.makeProfile() })
                        onClose()
                    }
                    .keyboardShortcut(.defaultAction)
                    .disabled(selectedCount == 0)
                }
            }
            .padding(20)
        }
        .frame(width: 480)
        .frame(maxHeight: 560)
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct FoundRow: View {
    @Binding var item: FoundProfile

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Toggle("Add \(item.name)", isOn: $item.include)
                .labelsHidden()
                .toggleStyle(.checkbox)
                .padding(.top, 6)

            Circle()
                .fill(item.tint.gradient)
                .frame(width: 28, height: 28)
                .overlay(
                    Text(item.name.prefix(1).uppercased())
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                )

            VStack(alignment: .leading, spacing: 3) {
                TextField("Name", text: $item.name)
                    .textFieldStyle(.roundedBorder)
                    .labelsHidden()
                folderLine("Code", item.codeDir)
                folderLine("Desktop", item.desktopDir)
            }

            ColorPicker(
                "Color",
                selection: Binding(get: { item.tint }, set: { item.customColor = $0 }),
                supportsOpacity: false
            )
            .labelsHidden()
            .padding(.top, 2)
            .help("Pick a color")
        }
        .padding(.vertical, 4)
        .opacity(item.include ? 1 : 0.5)
    }

    private func folderLine(_ label: String, _ path: String?) -> some View {
        HStack(spacing: 4) {
            Text(label)
                .foregroundStyle(.tertiary)
                .frame(width: 50, alignment: .leading)
            Text(path.map { ($0 as NSString).abbreviatingWithTildeInPath } ?? "none yet, made when first opened")
                .foregroundStyle(path == nil ? .tertiary : .secondary)
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .font(.caption)
    }
}

@MainActor
final class DiscoveryWindowController {
    private var window: NSWindow?
    private let store: ProfileStore

    init(store: ProfileStore) {
        self.store = store
    }

    /// Searches and shows the results. With `onlyIfFound`, stays quiet when
    /// there's nothing new (used on first launch).
    func searchAndShow(onlyIfFound: Bool = false) {
        let found = Discovery.search(excluding: store.profiles)
        if found.isEmpty && onlyIfFound { return }

        window?.close()
        let view = DiscoveryView(found: found) { [weak self] profiles in
            self?.store.profiles.append(contentsOf: profiles)
        } onClose: { [weak self] in
            self?.window?.close()
        }
        let window = NSWindow(contentViewController: NSHostingController(rootView: view))
        window.title = "Find Claude Profiles"
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        window.center()
        self.window = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }
}
