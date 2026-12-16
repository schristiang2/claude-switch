import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let store = ProfileStore()
    private var statusBar: StatusBarController?
    private var settings: SettingsWindowController?
    private var discovery: DiscoveryWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Menu bar only: no Dock icon.
        NSApp.setActivationPolicy(.accessory)
        NSApp.mainMenu = Self.makeMainMenu()

        // `ClaudeSwitch --find-profiles`: print what the search finds and quit.
        if CommandLine.arguments.contains("--find-profiles") {
            for (label, existing) in [("all", [Profile]()), ("new", store.profiles)] {
                print("[\(label)]")
                for f in Discovery.search(excluding: existing) {
                    print("  \(f.name) (\(f.color.rawValue))  code: \(f.codeDir ?? "-")  desktop: \(f.desktopDir ?? "-")")
                }
            }
            exit(0)
        }
        if CommandLine.arguments.contains("--snapshot") {
            Snapshot.renderAndExit()
            return
        }
        let discovery = DiscoveryWindowController(store: store)
        self.discovery = discovery
        let settings = SettingsWindowController(store: store) { discovery.searchAndShow() }
        self.settings = settings
        statusBar = StatusBarController(store: store) { settings.show() }

        // First launch: look for Claude profiles already on this Mac, and
        // only show the window if there's something new to add.
        if !UserDefaults.standard.bool(forKey: "didFirstSearch") {
            UserDefaults.standard.set(true, forKey: "didFirstSearch")
            discovery.searchAndShow(onlyIfFound: true)
        }
    }

    /// Opening the app again (from Finder, Spotlight or `open`) while it's
    /// running shows the settings window.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        settings?.show()
        return false
    }

    /// The menu bar isn't shown for a menu bar app, but its shortcuts still
    /// work: ⌘Q, ⌘W, ⌘, and copy/paste in text fields.
    private static func makeMainMenu() -> NSMenu {
        let main = NSMenu()

        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Quit Claude Switch",
                        action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        main.addItem(submenu: appMenu)

        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        main.addItem(submenu: edit)

        let window = NSMenu(title: "Window")
        window.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        main.addItem(submenu: window)

        return main
    }
}

private extension NSMenu {
    func addItem(submenu: NSMenu) {
        let item = NSMenuItem()
        item.submenu = submenu
        addItem(item)
    }
}
