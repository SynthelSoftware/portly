import PortlyCore
import SwiftUI

struct KillButton: View {
    let process: ProcessSummary
    let action: () -> Void
    @State private var isHovered = false

    private var denyReason: DenyReason? {
        if case .denied(let reason) = process.killPolicy {
            return reason
        }
        return nil
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark.circle.fill")
                .font(.body)
                .foregroundStyle(isHovered && denyReason == nil ? Color.red : Color.secondary)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .disabled(denyReason != nil)
        .onHover { isHovered = $0 }
        .accessibilityLabel("Kill \(process.name)")
        .accessibilityHint(denyReason?.explanation ?? "Quits the process that holds this port.")
        // AppKit does not show tooltips for disabled controls, so the tooltip lives on a wrapper.
        .padding(2)
        .contentShape(Rectangle())
        .help(denyReason?.explanation ?? "Kill \(process.name)")
    }
}
