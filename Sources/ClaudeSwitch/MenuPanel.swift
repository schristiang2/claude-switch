import SwiftUI

/// The panel that drops down from the menu bar icon.
struct MenuPanel: View {
    var openSettings: () -> Void = {}
    /// Closes the panel (after opening Claude).
    var dismiss: () -> Void = {}
    @Environment(ProfileStore.self) private var store

    var body: some View {
        VStack(spacing: 10) {
            VStack(spacing: 2) {
                if store.profiles.isEmpty {
                    Text("No profiles yet. Add one in Claude Switch.")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                }
                ForEach(store.profiles) { profile in
                    ProfileRow(profile: profile, terminalID: store.terminalID, dismiss: dismiss)
                }
            }
            .padding(6)
            .moduleBackground()

            Button {
                openSettings()
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: 13, weight: .semibold))
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(.primary.opacity(0.10)))
                    Text("Open Claude Switch")
                        .font(.system(size: 13, weight: .medium))
                    Spacer(minLength: 0)
                }
                .padding(6)
            }
            .buttonStyle(ModuleRowButtonStyle())
            .padding(0)
            .moduleBackground()
        }
        .glassGroup()
        .padding(12)
        .frame(width: 320)
    }
}

private struct ProfileRow: View {
    let profile: Profile
    let terminalID: String
    let dismiss: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            ProfileAvatar(profile: profile)

            VStack(alignment: .leading, spacing: 1) {
                Text(profile.name)
                    .font(.system(size: 13, weight: .semibold))
                Text(profile.codeDirDisplay)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer(minLength: 8)

            Button {
                dismiss()
                do { try Launcher.openCode(profile, terminalID: terminalID) }
                catch { Launcher.showError(error) }
            } label: {
                Text(">_")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
            }
            .buttonStyle(CircleButtonStyle())
            .help("Open Claude Code as \(profile.name)")

            Button {
                dismiss()
                do { try Launcher.openDesktop(profile) }
                catch { Launcher.showError(error) }
            } label: {
                AppIconView(bundleID: AppIcon.claudeBundleID, size: 20)
            }
            .buttonStyle(CircleButtonStyle())
            .help("Open Claude as \(profile.name)")
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 5)
    }
}
