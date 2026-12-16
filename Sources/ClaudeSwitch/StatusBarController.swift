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
    private let panel: FloatingPanel
    private let hosting: NSHostingView<AnyView>
    private var clickMonitor: Any?
    private var keyMonitor: Any?

    init(store: ProfileStore, openSettings: @escaping () -> Void) {
        hosting = NSHostingView(rootView: AnyView(EmptyView()))
        panel = FloatingPanel()
        super.init()

        hosting.rootView = AnyView(
            MenuPanel(openSettings: { [weak self] in
                self?.close()
                openSettings()
            }, dismiss: { [weak self] in
                self?.close()
            })
            .environment(store)
        )
        panel.contentView = hosting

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
        panel.isVisible ? close() : show()
    }

    private func show() {
        guard let button = statusItem.button, let buttonWindow = button.window else { return }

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
        guard panel.isVisible else { return }
        stopMonitoring()
        statusItem.button?.highlight(false)
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.1
            panel.animator().alphaValue = 0
        } completionHandler: { [weak self] in
            Task { @MainActor in self?.panel.orderOut(nil) }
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
            defer: false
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

/// The settings window, opened from "Open Claude Switch".
@MainActor
final class SettingsWindowController {
    private var window: NSWindow?
    private let store: ProfileStore
    private let searchAgain: () -> Void

    init(store: ProfileStore, searchAgain: @escaping () -> Void) {
        self.store = store
        self.searchAgain = searchAgain
    }

    func show() {
        if window == nil {
            let controller = NSHostingController(
                rootView: SettingsView(searchAgain: searchAgain).environment(store))
            let window = NSWindow(contentViewController: controller)
            window.title = "Claude Switch"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.center()
            self.window = window
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}
