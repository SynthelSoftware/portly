import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Portly is a regular app only while its window is open; afterwards it lives in the menu bar alone.
        NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification, object: nil, queue: .main
        ) { note in
            guard (note.object as? NSWindow)?.identifier?.rawValue == AppWindow.id else { return }
            NSApp.setActivationPolicy(.accessory)
        }
        if launchedAsLoginItem {
            mainWindow?.close()
        } else {
            showMainWindow()
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showMainWindow()
        return false
    }

    private var mainWindow: NSWindow? {
        NSApp.windows.first { $0.identifier?.rawValue == AppWindow.id }
    }

    private func showMainWindow() {
        // LSUIElement starts Portly as an accessory, which is never activated on its own, so the window would
        // open behind everything else. The policy has to change before activating for the menu bar to update.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        mainWindow?.makeKeyAndOrderFront(nil)
    }

    // The classic login-item Apple event flag. SMAppService launches may not set it, in which case the window
    // shows at login; comparing the launch time with the login session start would be the fallback.
    private var launchedAsLoginItem: Bool {
        guard let event = NSAppleEventManager.shared().currentAppleEvent else { return false }
        return event.eventID == kAEOpenApplication
            && event.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
    }
}
