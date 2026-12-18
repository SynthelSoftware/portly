import AppKit
import PortlyCore
import SwiftUI

struct PortRow: View {
    let port: ListeningPort
    let icon: NSImage?
    let killState: PortStore.KillState?
    /// Set by arrow-key navigation; keyboard focus itself stays in the search field.
    let isHighlighted: Bool
    let onOpen: () -> Void
    let onKill: () -> Void
    let onForceQuit: () -> Void
    @State private var isHovered = false

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            ProcessIcon(image: icon)
            info
                .accessibilityElement(children: .ignore)
                .accessibilityLabel([port.accessibilityDescription, status].compactMap { $0 }.joined(separator: ", "))
                .accessibilityAddTraits(isHighlighted ? [.isButton, .isSelected] : .isButton)
                .accessibilityHint("Shows details")
                .accessibilityAction(.default, onOpen)
            Spacer(minLength: 4)
            trailing
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background {
            if isHovered {
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(Color(nsColor: .quaternaryLabelColor))
            }
        }
        .overlay {
            if isHighlighted {
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .strokeBorder(Color(nsColor: .keyboardFocusIndicatorColor), lineWidth: 3)
            }
        }
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .onTapGesture(perform: onOpen)
    }

    private var info: some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(String(port.port))
                    .font(.body.monospacedDigit().bold())
                Text(port.process.name)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if let folder = port.process.folderName {
                    Text("· \(folder)")
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .help(port.process.workingDirectory ?? folder)
                }
            }
            Text(secondaryLine)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.tail)
                .help(port.addressList)
            if let status {
                Text(status)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
    }

    @ViewBuilder
    private var trailing: some View {
        switch killState {
        case .inFlight:
            ProgressView()
                .controlSize(.small)
                .accessibilityLabel("Quitting \(port.process.name)")
        case .finished(.stillRunning, _):
            Button("Force Quit", action: onForceQuit)
                .controlSize(.small)
                .help("\(port.process.name) didn’t quit. Force Quit ends it immediately and may lose unsaved work.")
                .accessibilityLabel("Force Quit \(port.process.name)")
        default:
            KillButton(process: port.process, action: onKill)
        }
    }

    private var secondaryLine: String {
        var parts: [String] = []
        if port.proto == .udp {
            parts.append("UDP")
        }
        if port.isReachable {
            parts.append(port.addressList)
        }
        parts.append("PID \(port.process.identity.pid)")
        return parts.joined(separator: " · ")
    }

    private var status: String? {
        killState?.message ?? (port.process.isLimited ? "Limited info" : nil)
    }
}

struct ProcessIcon: View {
    let image: NSImage?
    var size: CGFloat = 18

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
            } else {
                Image(systemName: "terminal")
                    .font(.system(size: size * 0.8))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
