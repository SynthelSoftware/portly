import AppKit
import PortlyCore
import SwiftUI

struct ProcessDetailView: View {
    let process: ProcessSummary
    /// nil while loading, `.some(nil)` once the process has quit.
    let details: ProcessDetails??
    let icon: NSImage?
    let killState: PortStore.KillState?
    let onBack: () -> Void
    let onKill: () -> Void
    let onForceQuit: () -> Void
    @AccessibilityFocusState private var headerFocused: Bool

    private var hasQuit: Bool {
        if case .some(.none) = details { return true }
        return false
    }

    private var denyReason: DenyReason? {
        if case .denied(let reason) = process.killPolicy { return reason }
        return nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: onBack) {
                Label("Back", systemImage: "chevron.left")
            }
            .buttonStyle(.borderless)
            .help("Back to the list (Esc)")
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            Divider()
            CappedScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    header
                    if hasQuit {
                        Text("This process has quit.")
                            .foregroundStyle(.secondary)
                    } else {
                        info
                        connections
                    }
                }
                .padding(12)
            }
            if !hasQuit {
                Divider()
                actions
            }
        }
        .onAppear { headerFocused = true }
    }

    private var header: some View {
        HStack(spacing: 10) {
            ProcessIcon(image: icon, size: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(process.name)
                    .font(.headline)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if process.isLimited {
                    Text("Limited info")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        .accessibilityFocused($headerFocused)
    }

    private var info: some View {
        VStack(alignment: .leading, spacing: 6) {
            LabeledContent("Path") {
                if let path = process.path {
                    Text(path)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .help(path)
                } else {
                    Text("Unavailable").foregroundStyle(.secondary)
                }
            }
            if let folder = process.abbreviatedFolder, process.workingDirectory != "/" {
                LabeledContent("Folder") {
                    Text(folder)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .help(process.workingDirectory ?? folder)
                }
            }
            LabeledContent("PID", value: String(process.identity.pid))
            LabeledContent("Parent PID", value: details??.parentPID.map(String.init) ?? "–")
            LabeledContent("Started") {
                let started = Date(timeIntervalSince1970: TimeInterval(process.identity.startTime) / 1_000_000)
                Text(started.formatted(.relative(presentation: .named)))
                    .help(started.formatted(date: .abbreviated, time: .shortened))
            }
        }
        .font(.callout.monospacedDigit())
        .textSelection(.enabled)
    }

    @ViewBuilder
    private var connections: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Connections")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .accessibilityAddTraits(.isHeader)
            if let loaded = details ?? nil {
                if loaded.connections.isEmpty {
                    Text("No open sockets.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                // A browser can hold hundreds of sockets; laying them all out costs tens of ms per refresh.
                // LazyVStack is not an option because CappedScrollView measures the full content height.
                ForEach(loaded.connections.prefix(50), id: \.self) { connection in
                    ConnectionRow(connection: connection)
                }
                if loaded.connections.count > 50 {
                    Text("and \(loaded.connections.count - 50) more")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } else {
                ProgressView().controlSize(.small)
            }
        }
    }

    private var actions: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Button("Kill", action: onKill)
                    .help(denyReason?.explanation ?? "Ask \(process.name) to quit (⌘⌫)")
                    .accessibilityHint(denyReason?.explanation ?? "Asks the process to quit.")
                    .disabled(denyReason != nil)
                Button("Force Quit", action: onForceQuit)
                    .help(denyReason?.explanation ?? "End \(process.name) immediately. Unsaved work may be lost.")
                    .accessibilityHint(denyReason?.explanation ?? "Ends the process immediately.")
                    .disabled(denyReason != nil)
                if killState == .inFlight {
                    ProgressView()
                        .controlSize(.small)
                        .accessibilityLabel("Quitting \(process.name)")
                }
                Spacer()
                if let port = browserPort {
                    Button {
                        open(port)
                    } label: {
                        Label("Open in Browser", systemImage: "globe")
                            .labelStyle(.iconOnly)
                    }
                    .buttonStyle(.borderless)
                    .help(Text(verbatim: "Open http://localhost:\(port)"))
                }
                Button(action: reveal) {
                    Label("Reveal in Finder", systemImage: "folder")
                        .labelStyle(.iconOnly)
                }
                .buttonStyle(.borderless)
                .disabled(revealURL == nil)
                .help(revealURL == nil ? "The folder and executable path couldn’t be read." : "Reveal in Finder")
                copyMenu
            }
            .disabled(killState == .inFlight)
            if let message = denyReason?.explanation ?? killState?.message {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .controlSize(.small)
        .padding(10)
    }

    private var copyMenu: some View {
        Menu {
            Button("Path") { copy(process.path ?? "") }
                .disabled(process.path == nil)
            Button("Folder") { copy(process.workingDirectory ?? "") }
                .disabled(process.workingDirectory == nil || process.workingDirectory == "/")
            Button("PID") { copy(String(process.identity.pid)) }
        } label: {
            Label("Copy", systemImage: "doc.on.doc")
                .labelStyle(.iconOnly)
        }
        .menuStyle(.button)
        .buttonStyle(.borderless)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Copy")
    }

    /// The lowest TCP listener is usually the one a dev server prints.
    private var browserPort: UInt16? {
        (details ?? nil)?.connections.filter { $0.proto == .tcp && $0.state == .listen }.map(\.localPort).min()
    }

    /// The project folder first, since that is what a developer is after; then the app bundle, then the binary.
    private var revealURL: URL? {
        if let folder = process.workingDirectory, folder != "/" {
            return URL(fileURLWithPath: folder, isDirectory: true)
        }
        guard let path = process.path else { return nil }
        // The bundle only counts when it contains the libproc path, so a reused PID can't redirect us.
        if let bundle = NSRunningApplication(processIdentifier: process.identity.pid)?.bundleURL,
            path.hasPrefix(bundle.path + "/")
        {
            return bundle
        }
        return URL(fileURLWithPath: path)
    }

    private func reveal() {
        guard let url = revealURL else { return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    /// Hands the URL to the default browser; Portly itself never connects.
    private func open(_ port: UInt16) {
        guard let url = URL(string: "http://localhost:\(port)") else { return }
        NSWorkspace.shared.open(url)
    }

    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}

private struct ConnectionRow: View {
    let connection: Connection

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(endpoints)
                .font(.caption.monospacedDigit())
                .lineLimit(1)
                .truncationMode(.middle)
                .help(endpoints)
            Text([connection.proto.rawValue, connection.state?.displayName].compactMap { $0 }.joined(separator: " · "))
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(connection.accessibilityDescription)
    }

    private var endpoints: String {
        connection.remote.map { "\(connection.local) → \($0)" } ?? connection.local
    }
}

#if DEBUG
struct ProcessDetailView_Previews: PreviewProvider {
    static var previews: some View {
        ProcessDetailView(
            process: PreviewFixtures.details.summary, details: .some(PreviewFixtures.details), icon: nil,
            killState: nil, onBack: {}, onKill: {}, onForceQuit: {}
        )
        .frame(width: 340)
        .previewDisplayName("Loaded")
        ProcessDetailView(
            process: PreviewFixtures.details.summary, details: .some(nil), icon: nil, killState: nil,
            onBack: {}, onKill: {}, onForceQuit: {}
        )
        .frame(width: 340)
        .previewDisplayName("Quit")
    }
}
#endif
