import SwiftUI

struct AboutView: View {
    var body: some View {
        VStack(spacing: 8) {
            Text("See which app is using each port on your Mac, and stop it with one click.")
                .multilineTextAlignment(.center)
            Text("Portly runs entirely on your Mac and never connects to the internet.")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Text("© 2026 Synthel")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
        .accessibilityElement(children: .combine)
    }
}
