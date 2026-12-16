import AppKit
import SwiftUI

/// `ClaudeSwitch --snapshot` opens the menu panel and the settings view in
/// ordinary windows for a few seconds and prints their window numbers, so
/// they can be captured with `screencapture -l <number>` without clicking
/// the menu bar. Development aid only.
@MainActor
enum Snapshot {
    private static var windows: [NSWindow] = []

    static func renderAndExit() {
        let store = ProfileStore()
        let dark = CommandLine.arguments.contains("--dark")
        NSApp.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)

        let panel = makeWindow(
            MenuPanel().environment(store),
            origin: CGPoint(x: 80, y: 300),
            panelStyle: true
        )
        let settings = makeWindow(
            SettingsView().environment(store),
            origin: CGPoint(x: 460, y: 120),
            panelStyle: false
        )
        NSApp.activate(ignoringOtherApps: true)
        print("panel \(panel.windowNumber)")
        print("settings \(settings.windowNumber)")
        fflush(stdout)

        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--out"), i + 1 < args.count {
            let folder = args[i + 1]
            let mode = dark ? "dark" : "light"
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                save(panel, to: "\(folder)/menu-\(mode).png")
                save(settings, to: "\(folder)/settings-\(mode).png")
                exit(0)
            }
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 6) { exit(0) }
        }
    }

    /// Draws the window's content (controls included; blur and glass are not
    /// captured this way) to a PNG.
    private static func save(_ window: NSWindow, to path: String) {
        guard let view = window.contentView,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        let bg = NSImage(size: view.bounds.size, flipped: false) { rect in
            (window.effectiveAppearance.name == .darkAqua ? NSColor(white: 0.17, alpha: 1) : NSColor(white: 0.94, alpha: 1)).setFill()
            rect.fill()
            rep.draw(in: rect)
            return true
        }
        guard let tiff = bg.tiffRepresentation,
              let out = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else { return }
        try? out.write(to: URL(fileURLWithPath: path))
        print("wrote \(path)")
    }

    private static func makeWindow(_ view: some View, origin: CGPoint, panelStyle: Bool) -> NSWindow {
        let hosting = NSHostingView(rootView: view)
        hosting.frame.size = hosting.fittingSize

        let window: NSWindow
        if panelStyle {
            // Mimic the menu bar extra panel: borderless, rounded, translucent.
            window = NSPanel(
                contentRect: CGRect(origin: origin, size: hosting.frame.size),
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered, defer: false
            )
            let effect = NSVisualEffectView(frame: hosting.bounds)
            effect.material = .popover
            effect.state = .active
            effect.wantsLayer = true
            effect.layer?.cornerRadius = 16
            effect.layer?.masksToBounds = true
            effect.addSubview(hosting)
            window.contentView = effect
            window.isOpaque = false
            window.backgroundColor = .clear
            window.hasShadow = true
        } else {
            window = NSWindow(
                contentRect: CGRect(origin: origin, size: hosting.frame.size),
                styleMask: [.titled, .closable],
                backing: .buffered, defer: false
            )
            window.title = "Claude Switch"
            window.contentView = hosting
        }
        window.level = .floating
        window.orderFrontRegardless()
        windows.append(window)
        return window
    }
}
