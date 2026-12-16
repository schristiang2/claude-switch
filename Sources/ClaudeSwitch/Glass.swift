import SwiftUI

// Control Center-style building blocks. On macOS 26+ they use Liquid Glass;
// on macOS 14–15 they fall back to the system's translucent fills.

extension View {
    /// A Control Center module: a rounded tile behind a group of controls.
    @ViewBuilder
    func moduleBackground(cornerRadius: CGFloat = 18) -> some View {
        if #available(macOS 26.0, *) {
            self.glassEffect(.regular, in: .rect(cornerRadius: cornerRadius))
        } else {
            self.background(.quaternary.opacity(0.6), in: .rect(cornerRadius: cornerRadius))
        }
    }

    @ViewBuilder
    func glassGroup(spacing: CGFloat = 10) -> some View {
        if #available(macOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) { self }
        } else {
            self
        }
    }
}

/// The round buttons Control Center uses for toggles (Wi-Fi, Bluetooth, …).
struct CircleButtonStyle: ButtonStyle {
    var diameter: CGFloat = 30

    func makeBody(configuration: Configuration) -> some View {
        CircleButtonBody(configuration: configuration, diameter: diameter)
    }

    private struct CircleButtonBody: View {
        let configuration: Configuration
        let diameter: CGFloat
        @State private var hovering = false

        var body: some View {
            let base = configuration.label
                .frame(width: diameter, height: diameter)
                .contentShape(Circle())
                .scaleEffect(configuration.isPressed ? 0.92 : 1)
                .animation(.spring(duration: 0.18), value: configuration.isPressed)
                .onHover { hovering = $0 }

            if #available(macOS 26.0, *) {
                // Glass reacts to clicks but not to hover, so brighten it
                // while the pointer is over the button, like Control Center.
                base.glassEffect(
                    hovering
                        ? .regular.tint(.white.opacity(configuration.isPressed ? 0.35 : 0.22)).interactive()
                        : .regular.interactive(),
                    in: .circle
                )
                .animation(.easeOut(duration: 0.12), value: hovering)
            } else {
                base.background(
                    Circle().fill(.primary.opacity(
                        configuration.isPressed ? 0.22 : (hovering ? 0.16 : 0.10)
                    ))
                )
            }
        }
    }
}

/// A full-width row inside a module that highlights on hover, like menu rows.
struct ModuleRowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        RowBody(configuration: configuration)
    }

    private struct RowBody: View {
        let configuration: Configuration
        @State private var hovering = false

        var body: some View {
            configuration.label
                .contentShape(.rect(cornerRadius: 12))
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(.primary.opacity(
                            configuration.isPressed ? 0.16 : (hovering ? 0.11 : 0)
                        ))
                )
                .animation(.easeOut(duration: 0.12), value: hovering)
                .onHover { hovering = $0 }
        }
    }
}

/// A profile's colored initial, like an account avatar.
struct ProfileAvatar: View {
    let name: String
    let tint: Color
    var size: CGFloat = 30

    init(name: String, tint: Color, size: CGFloat = 30) {
        self.name = name
        self.tint = tint
        self.size = size
    }

    init(profile: Profile, size: CGFloat = 30) {
        self.init(name: profile.name, tint: profile.tint, size: size)
    }

    var body: some View {
        Circle()
            .fill(tint.gradient)
            .frame(width: size, height: size)
            .overlay(
                Text(name.prefix(1).uppercased())
                    .font(.system(size: size * 0.45, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
            )
    }
}

/// An installed app's icon, or a neutral placeholder if it isn't installed.
struct AppIconView: View {
    let bundleID: String
    var size: CGFloat

    var body: some View {
        if let icon = AppIcon.image(for: bundleID) {
            Image(nsImage: icon)
                .resizable()
                .interpolation(.high)
                .frame(width: size, height: size)
        } else {
            Image(systemName: "app.dashed")
                .font(.system(size: size * 0.7))
                .foregroundStyle(.secondary)
                .frame(width: size, height: size)
        }
    }
}
