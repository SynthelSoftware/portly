import SwiftUI

@main
struct PortlyApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var store = PortStore()
    @AppStorage("showInMenuBar") private var showInMenuBar = true

    var body: some Scene {
        Window("Portly", id: AppWindow.id) {
            AppWindow(showInMenuBar: $showInMenuBar)
                .onChange(of: showInMenuBar) { shown in
                    if !shown { store.setPanelVisible(false) }
                }
        }
        .windowResizability(.contentSize)

        MenuBarExtra("Portly", systemImage: "point.3.connected.trianglepath.dotted", isInserted: $showInMenuBar) {
            PanelView()
                .environmentObject(store)
        }
        .menuBarExtraStyle(.window)
    }
}
