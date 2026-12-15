import AppKit

MainActor.assumeIsolated {
    let application = NSApplication.shared
    let appDelegate = WindowController()
    application.delegate = appDelegate
    application.setActivationPolicy(.accessory)
    withExtendedLifetime(appDelegate) { application.run() }
}
