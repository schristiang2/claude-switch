import SwiftUI

/// The small settings window opened by "Open Claude Switch".
struct SettingsView: View {
    let searchAgain: () -> Void
    @Environment(ProfileStore.self) private var store
    @State private var editing: Profile?
    @State private var dragging: Profile?

    var body: some View {
        @Bindable var store = store

        Form {
            Section {
                ForEach(store.profiles) { profile in
                    HStack(spacing: 10) {
                        Image(systemName: "line.3.horizontal")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.tertiary)
                            .help("Drag to reorder")
                        ProfileAvatar(profile: profile, size: 26)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(profile.name)
                            Text(profile.codeDirDisplay)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Edit…") { editing = profile }
                    }
                    .padding(.vertical, 2)
                    .contentShape(.rect)
                    .opacity(dragging?.id == profile.id ? 0.4 : 1)
                    // Forms on macOS don't support .onMove, so rows reorder
                    // live as you drag one over another.
                    .onDrag {
                        dragging = profile
                        return NSItemProvider(object: profile.id.uuidString as NSString)
                    }
                    .onDrop(of: [.text], delegate: ReorderDropDelegate(
                        target: profile,
                        profiles: $store.profiles,
                        dragging: $dragging
                    ))
                }
            } header: {
                HStack {
                    Text("Profiles")
                    Spacer()
                    Button {
                        editing = store.newProfileDraft()
                    } label: {
                        Label("Add Profile", systemImage: "plus")
                    }
                    .buttonStyle(.borderless)
                    .labelStyle(.iconOnly)
                    .help("Add a profile")
                }
            } footer: {
                VStack(alignment: .trailing, spacing: 4) {
                    HStack(alignment: .firstTextBaseline) {
                        Button("Search Again…") { searchAgain() }
                            .help("Look for Claude profiles on this Mac")
                        Spacer()
                        Text("Drag to reorder. The menu shows profiles in this order.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if let error = store.saveError {
                        Text(error)
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                }
            }

            Section("Terminal") {
                TerminalPicker(selection: $store.terminalID, terminals: store.terminals)
                    .padding(.vertical, 4)
            }

            Section {
                Toggle("Open at login", isOn: Binding(
                    get: { store.loginState == .on },
                    set: { store.setOpenAtLogin($0) }
                ))
                .toggleStyle(.switch)
                .tint(.blue)
                if store.loginState == .needsApproval {
                    HStack {
                        Text("Turned off in System Settings. Allow it under Login Items.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Open Login Items") { LoginItem.openSystemSettings() }
                    }
                }
                if let error = store.loginError {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }

            Section {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Claude Switch")
                        Text("Free and open source · MIT License")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Feedback…") {
                        // Opens a new email in the default mail app.
                        if let url = URL(string: "mailto:hello@christiangibson.com?subject=Claude%20Switch%20Feedback") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                    .help("Send feedback")
                    Button("Quit") { NSApp.terminate(nil) }
                }
            }
        }
        .formStyle(.grouped)
        // The window sizes itself to fit everything, so it never scrolls.
        .scrollDisabled(true)
        // Pick up changes made in System Settings while the app was open.
        .onAppear { store.refreshLoginState() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            store.refreshLoginState()
        }
        // A drop anywhere else in the window still ends the drag.
        .onDrop(of: [.text], isTargeted: nil) { _ in
            dragging = nil
            return true
        }
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
        .sheet(item: $editing) { profile in
            let isNew = !store.profiles.contains { $0.id == profile.id }
            ProfileEditor(profile: profile, isNew: isNew) { updated in
                if let i = store.profiles.firstIndex(where: { $0.id == updated.id }) {
                    store.profiles[i] = updated
                } else {
                    store.profiles.append(updated)
                }
            } onDelete: {
                store.profiles.removeAll { $0.id == profile.id }
            }
        }
    }
}

/// Installed terminal apps as tiles with their real icons.
private struct TerminalPicker: View {
    @Binding var selection: String
    let terminals: [TerminalApp]

    var body: some View {
        HStack(spacing: 10) {
            ForEach(terminals) { app in
                let selected = app.id == selection
                Button {
                    selection = app.id
                } label: {
                    VStack(spacing: 6) {
                        AppIconView(bundleID: app.id, size: 44)
                        Text(app.name)
                            .font(.caption)
                            .foregroundStyle(selected ? .primary : .secondary)
                    }
                    .frame(width: 78, height: 78)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(selected ? Color.accentColor.opacity(0.15) : .clear)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .strokeBorder(selected ? Color.accentColor : .clear, lineWidth: 2)
                    )
                    .contentShape(.rect(cornerRadius: 12))
                }
                .buttonStyle(.plain)
                .help("Open Claude Code in \(app.name)")
            }
            Spacer(minLength: 0)
        }
    }
}

private struct ProfileEditor: View {
    @State var profile: Profile
    /// A profile that isn't in the list yet: Save adds it, Cancel drops it.
    let isNew: Bool
    let onSave: (Profile) -> Void
    let onDelete: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                ProfileAvatar(profile: profile, size: 40)
                Text(profile.name.isEmpty ? (isNew ? "New Profile" : "Profile") : profile.name)
                    .font(.title3.weight(.semibold))
                Spacer()
            }
            .padding([.horizontal, .top], 20)
            .padding(.bottom, 4)

            Form {
                TextField("Name", text: $profile.name)
                    .onChange(of: profile.name) { oldName, newName in
                        // While adding, folders follow the name unless the
                        // user picked their own.
                        guard isNew else { return }
                        let old = ProfileStore.defaultFolders(for: oldName)
                        let new = ProfileStore.defaultFolders(for: newName)
                        if profile.codeDir == old.code { profile.codeDir = new.code }
                        if profile.desktopDir == old.desktop { profile.desktopDir = new.desktop }
                    }

                LabeledContent("Color") {
                    HStack(spacing: 8) {
                        ForEach(ProfileColor.allCases) { c in
                            Button {
                                profile.color = c
                                profile.customColor = nil
                            } label: {
                                Circle()
                                    .fill(c.color.gradient)
                                    .frame(width: 18, height: 18)
                                    .overlay(
                                        Circle()
                                            .strokeBorder(.primary.opacity(
                                                profile.customColor == nil && c == profile.color ? 0.8 : 0
                                            ), lineWidth: 2)
                                            .padding(-3)
                                    )
                            }
                            .buttonStyle(.plain)
                            .help(c.rawValue.capitalized)
                        }

                        Divider().frame(height: 16)

                        // The standard macOS color well: opens the system
                        // Colors panel so any color can be picked.
                        ColorPicker(
                            "Custom color",
                            selection: Binding(
                                get: { profile.tint },
                                set: { profile.customColor = $0 }
                            ),
                            supportsOpacity: false
                        )
                        .labelsHidden()
                        .help("Pick any color")
                    }
                }

                FolderRow(title: "Claude Code folder", path: $profile.codeDir)
                FolderRow(title: "Claude Desktop folder", path: $profile.desktopDir)
                FolderRow(title: "Claude Code starts in", path: $profile.startDir)
            }
            .formStyle(.grouped)
            .scrollDisabled(true)

            HStack {
                if !isNew {
                    Button("Delete Profile", role: .destructive) {
                        onDelete()
                        dismiss()
                    }
                }
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(isNew ? "Add Profile" : "Save") {
                    profile.name = profile.name.trimmingCharacters(in: .whitespaces)
                    onSave(profile)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(profile.name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(20)
        }
        .frame(width: 440)
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct FolderRow: View {
    let title: String
    @Binding var path: String

    private func choose() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.showsHiddenFiles = true // profile folders like ~/.claude are hidden
        panel.prompt = "Choose"
        panel.message = title
        let current = URL(fileURLWithPath: path)
        panel.directoryURL = FileManager.default.fileExists(atPath: path)
            ? current : current.deletingLastPathComponent()
        if panel.runModal() == .OK, let url = panel.url {
            path = url.path
        }
    }

    var body: some View {
        LabeledContent(title) {
            HStack(spacing: 6) {
                Text((path as NSString).abbreviatingWithTildeInPath)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .foregroundStyle(.secondary)
                Button("Choose…") { choose() }
            }
        }
    }
}

/// Moves the dragged profile into place as it passes over other rows.
private struct ReorderDropDelegate: DropDelegate {
    let target: Profile
    @Binding var profiles: [Profile]
    @Binding var dragging: Profile?

    func dropEntered(info: DropInfo) {
        guard let dragging, dragging.id != target.id,
              let from = profiles.firstIndex(where: { $0.id == dragging.id }),
              let to = profiles.firstIndex(where: { $0.id == target.id })
        else { return }
        withAnimation(.snappy(duration: 0.2)) {
            profiles.move(fromOffsets: IndexSet(integer: from), toOffset: to > from ? to + 1 : to)
        }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        dragging = nil
        return true
    }

    func dropExited(info: DropInfo) {}
}
