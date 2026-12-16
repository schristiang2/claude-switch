import AppKit
import SwiftUI

/// Owns the menu bar icon and the drop-down panel.
///
/// SwiftUI's `MenuBarExtra` always draws its own rounded background behind the
/// content. To get the Control Center look (glass tiles floating straight over
/// the desktop), this uses a plain status item and a fully transparent panel.
@MainActor
final class StatusBarController: NSObject {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let store: ProfileStore
    private let openSettings: () -> Void
    /// Built on first click, then kept for instant reopening.
    private var panel: FloatingPanel?
    private var hosting: NSHostingView<MenuPanel>?
    private var clickMonitor: Any?
    private var keyMonitor: Any?

    init(store: ProfileStore, openSettings: @escaping () -> Void) {
        self.store = store
        self.openSettings = openSettings
        super.init()

        if let button = statusItem.button {
            let image = NSImage(
                systemSymbolName: "arrow.triangle.2.circlepath",
                accessibilityDescription: "Claude Switch"
            )
            image?.isTemplate = true
            button.image = image
            button.target = self
            button.action = #selector(toggle)
        }
    }

    @objc private func toggle() {
        (panel?.isVisible ?? false) ? close() : show()
    }

    private func makePanel() -> (FloatingPanel, NSHostingView<MenuPanel>) {
        let openSettings = openSettings
        let hosting = NSHostingView(rootView: MenuPanel(
            store: store,
            openSettings: { [weak self] in
                self?.close()
                openSettings()
            },
            dismiss: { [weak self] in self?.close() }
        ))
        let panel = FloatingPanel()
        panel.contentView = hosting
        return (panel, hosting)
    }

    private func show() {
        guard let button = statusItem.button, let buttonWindow = button.window else { return }
        if panel == nil { (panel, hosting) = makePanel() }
        guard let panel, let hosting else { return }
        AppIcon.clearCache() // notice apps installed or removed since last time

        let size = hosting.fittingSize
        let buttonFrame = buttonWindow.convertToScreen(button.convert(button.bounds, to: nil))
        let screen = buttonWindow.screen ?? NSScreen.main
        let visible = screen?.visibleFrame ?? .zero

        // Line the first tile up under the icon, like Control Center does.
        var x = buttonFrame.minX - 12
        x = min(max(x, visible.minX + 4), visible.maxX - size.width - 4)
        let y = buttonFrame.minY - size.height - 2

        panel.setFrame(CGRect(x: x, y: y, width: size.width, height: size.height), display: true)
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        panel.makeKey()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.12
            panel.animator().alphaValue = 1
        }
        button.highlight(true)
        startMonitoring()
    }

    func close() {
        guard let panel, panel.isVisible else { return }
        stopMonitoring()
        statusItem.button?.highlight(false)
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.1
            panel.animator().alphaValue = 0
        } completionHandler: { [weak panel] in
            Task { @MainActor in panel?.orderOut(nil) }
        }
    }

    private func startMonitoring() {
        // Clicks in other apps or on the desktop close the panel.
        clickMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]
        ) { [weak self] _ in
            Task { @MainActor in self?.close() }
        }
        // Escape closes it too.
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 {
                self?.close()
                return nil
            }
            return event
        }
    }

    private func stopMonitoring() {
        if let clickMonitor { NSEvent.removeMonitor(clickMonitor) }
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        clickMonitor = nil
        keyMonitor = nil
    }
}

/// A borderless, see-through panel: only the SwiftUI content is visible.
final class FloatingPanel: NSPanel {
    init() {
        super.init(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false // the glass tiles draw their own edges and depth
        level = .popUpMenu
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        isMovable = false
        hidesOnDeactivate = false
    }

    override var canBecomeKey: Bool { true }
}

/// A window that's built when shown and freed from memory when closed.
@MainActor
class OnDemandWindowController: NSObject, NSWindowDelegate {
    private(set) var window: NSWindow?

    func present(_ makeWindow: () -> NSWindow) {
        if window == nil {
            let window = makeWindow()
            window.isReleasedWhenClosed = false
            window.delegate = self
            self.window = window
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        willClose()
        // Let AppKit finish closing before the window is released, and keep
        // it if it was shown again in the meantime.
        let closing = notification.object as? NSWindow
        DispatchQueue.main.async { [weak self] in
            guard let self, let closing, self.window === closing, !closing.isVisible else { return }
            self.window = nil
        }
    }

    func willClose() {}
}

/// The settings window, opened from "Open Claude Switch".
@MainActor
final class SettingsWindowController: OnDemandWindowController {
    private let store: ProfileStore
    private let searchAgain: () -> Void
    private static let positionKey = "settingsWindowTopLeft"

    init(store: ProfileStore, searchAgain: @escaping () -> Void) {
        self.store = store
        self.searchAgain = searchAgain
    }

    func show() {
        store.refreshLoginState()
        AppIcon.clearCache()
        present {
            let window = NSWindow(contentViewController: NSHostingController(
                rootView: SettingsView(searchAgain: searchAgain).environment(store)))
            window.title = "Claude Switch"
            window.styleMask = [.titled, .closable]
            // Reopen where it was last closed, or centered the first time.
            window.center()
            if let saved = UserDefaults.standard.string(forKey: Self.positionKey) {
                window.setFrameTopLeftPoint(NSPointFromString(saved))
                // Back to center if that spot is off every screen now.
                if !NSScreen.screens.contains(where: { $0.visibleFrame.intersects(window.frame) }) {
                    window.center()
                }
            }
            return window
        }
    }

    override func willClose() {
        guard let frame = window?.frame else { return }
        let topLeft = NSPoint(x: frame.minX, y: frame.maxY)
        UserDefaults.standard.set(NSStringFromPoint(topLeft), forKey: Self.positionKey)
    }
}
