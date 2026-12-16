import AppKit

// Plain AppKit entry point. A SwiftUI `App` must declare at least one scene,
// and its placeholder Settings window kept popping up empty, so the app
// starts here instead and manages its own windows (see StatusBarController).
MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.run()
}
