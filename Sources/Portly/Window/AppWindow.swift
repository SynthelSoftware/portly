import SwiftUI

struct AppWindow: View {
    static let id = "main"

    @Binding var showInMenuBar: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header
            VStack(alignment: .leading, spacing: 10) {
                Toggle("Show Portly in menu bar", isOn: $showInMenuBar)
                    .toggleStyle(.switch)
                    .controlSize(.large)
                    .font(.title3)
                    .help("Off removes Portly from the menu bar and stops all scanning. Open Portly again to "
                        + "turn it back on.")
                LaunchAtLoginToggle()
            }
            TabView {
                AboutView()
                    .tabItem { Text("About") }
                LicenseView()
                    .tabItem { Text("License") }
            }
        }
        .padding(20)
        .frame(width: 420, height: 520)
    }

    private var header: some View {
        HStack(spacing: 12) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 56, height: 56)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Portly")
                    .font(.title2.weight(.semibold))
                Text(version)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Portly, \(version)")
    }

    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "–"
        let build = info?["CFBundleVersion"] as? String ?? "–"
        return "Version \(short) (\(build))"
    }
}
