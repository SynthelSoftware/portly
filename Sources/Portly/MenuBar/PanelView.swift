import PortlyCore
import SwiftUI

struct PanelView: View {
    private struct PendingKill {
        let process: ProcessSummary
        let signal: TerminationSignal
    }

    @EnvironmentObject private var store: PortStore
    @Environment(\.openWindow) private var openWindow
    @State private var query = ""
    @State private var confirming: PendingKill?
    /// Rows are highlighted rather than focused so that typing keeps going to the search field, as in Spotlight.
    @State private var highlighted: ListeningPort.ID?
    @FocusState private var searchFocused: Bool

    /// The latest read wins, so the detail view acts on a refreshed kill policy.
    private var selectedProcess: ProcessSummary? {
        (store.details ?? nil)?.summary ?? store.selected
    }

    var body: some View {
        // Filtered once per body; every subview below takes this list instead of recomputing it.
        let visible = store.ports.matching(query)
        VStack(spacing: 0) {
            if let process = selectedProcess {
                ProcessDetailView(
                    process: process,
                    details: store.details,
                    icon: store.icon(for: process),
                    killState: store.killStates[process.identity],
                    onBack: back,
                    onKill: { requestKill(process, .terminate) },
                    onForceQuit: { requestKill(process, .kill) }
                )
            } else {
                // A plain TextField has no clear button; NSSearchField would add one at the cost of an AppKit wrapper.
                TextField("Search ports, processes or PIDs", text: $query)
                    .textFieldStyle(.roundedBorder)
                    .focused($searchFocused)
                    .accessibilityLabel("Search ports, processes or PIDs")
                    .padding(10)
                Divider()
                content(visible)
            }
            Divider()
            footer
        }
        .frame(width: 340)
        .background { shortcuts(visible) }
        .onWindowVisibilityChange { store.setPanelVisible($0) }
        .onChange(of: query) { _ in highlighted = nil }
        .confirmationDialog(
            confirming.map { "\($0.signal == .kill ? "Force Quit" : "Kill") “\($0.process.name)”?" } ?? "",
            isPresented: Binding(get: { confirming != nil }, set: { if !$0 { confirming = nil } }),
            presenting: confirming
        ) { pending in
            Button(pending.signal == .kill ? "Force Quit" : "Kill", role: .destructive) {
                store.kill(pending.process, signal: pending.signal)
            }
            Button("Cancel", role: .cancel) {}
        } message: { pending in
            if case .needsConfirmation(let reason) = pending.process.killPolicy {
                Text(reason.message(for: pending.process.name))
            }
        }
    }

    @ViewBuilder
    private func content(_ visible: [ListeningPort]) -> some View {
        if !store.hasScanned {
            ProgressView("Scanning…")
                .controlSize(.small)
                .padding(.vertical, 32)
        } else if store.ports.isEmpty {
            unavailable("No Listening Ports", systemImage: "antenna.radiowaves.left.and.right.slash")
        } else if visible.isEmpty {
            unavailable(
                "No Results", systemImage: "magnifyingglass",
                description: "No port, process or PID matches “\(query)”.")
        } else {
            list(visible)
        }
    }

    private func list(_ visible: [ListeningPort]) -> some View {
        CappedScrollView {
            ScrollViewReader { proxy in
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(visible) { port in
                        PortRow(
                            port: port,
                            icon: store.icon(for: port.process),
                            killState: store.killStates[port.process.identity],
                            isHighlighted: port.id == highlighted,
                            onOpen: { open(port) },
                            onKill: { requestKill(port.process, .terminate) },
                            onForceQuit: { requestKill(port.process, .kill) }
                        )
                    }
                }
                .padding(6)
                .onChange(of: highlighted) { id in
                    if let id { proxy.scrollTo(id) }
                }
            }
        }
    }

    // ContentUnavailableView needs macOS 14.
    private func unavailable(_ title: String, systemImage: String, description: String? = nil) -> some View {
        VStack(spacing: 6) {
            Image(systemName: systemImage)
                .font(.system(size: 28))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text(title)
                .font(.headline)
            if let description {
                Text(description)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 32)
        .accessibilityElement(children: .combine)
    }

    private var footer: some View {
        HStack {
            Button("Open Portly…") {
                openWindow(id: AppWindow.id)
                // Same as AppDelegate.showMainWindow: become a regular app first, or the window opens behind.
                NSApp.setActivationPolicy(.regular)
                NSApp.activate(ignoringOtherApps: true)
            }
            Spacer()
            Button("Quit Portly") { NSApp.terminate(nil) }
                .keyboardShortcut("q")
                .help("Quit Portly (⌘Q)")
        }
        .padding(10)
    }

    /// Key equivalents reach the window before the search field's editor, which would otherwise swallow the
    /// arrows and Return. Disabled buttons let the key fall through, so Esc still closes the panel and ⌘⌫ still
    /// edits the search text when there is nothing to act on.
    private func shortcuts(_ visible: [ListeningPort]) -> some View {
        let highlightedPort = visible.first { $0.id == highlighted }
        let hasQuit = store.details == .some(nil)
        let killTarget = hasQuit ? nil : selectedProcess ?? highlightedPort?.process
        return Group {
            Button("Next") { move(1, in: visible) }
                .keyboardShortcut(.downArrow, modifiers: [])
                .disabled(store.selected != nil || visible.isEmpty)
            Button("Previous") { move(-1, in: visible) }
                .keyboardShortcut(.upArrow, modifiers: [])
                .disabled(store.selected != nil || highlighted == nil)
            Button("Show Details") { highlightedPort.map(open) }
                .keyboardShortcut(.return, modifiers: [])
                .disabled(store.selected != nil || highlightedPort == nil)
            Button("Kill") { killTarget.map { requestKill($0, .terminate) } }
                .keyboardShortcut(.delete, modifiers: .command)
                .disabled(killTarget == nil)
            Button("Back") { escape() }
                .keyboardShortcut(.cancelAction)
                .disabled(store.selected == nil && query.isEmpty)
        }
        .frame(width: 0, height: 0)
        .opacity(0)
        .accessibilityHidden(true)
    }

    private func move(_ delta: Int, in ports: [ListeningPort]) {
        guard let index = ports.firstIndex(where: { $0.id == highlighted }) else {
            if delta > 0, let first = ports.first { highlighted = first.id }
            return
        }
        let next = index + delta
        if next < 0 {
            highlighted = nil
        } else if next < ports.count {
            highlighted = ports[next].id
        }
    }

    private func open(_ port: ListeningPort) {
        highlighted = port.id
        store.select(port.process)
    }

    /// ⌘⌫ is also "delete to start of line" in the search field, so after Back it should only kill a row the
    /// user arrows to again, not the one the detail was opened from.
    private func back() {
        highlighted = nil
        store.select(nil)
        searchFocused = true
    }

    private func escape() {
        if store.selected != nil {
            back()
        } else {
            query = ""
        }
    }

    private func requestKill(_ process: ProcessSummary, _ signal: TerminationSignal) {
        if case .denied = process.killPolicy { return }
        // The user already confirmed the first attempt; Force Quit after it stalls is the follow-through.
        if signal == .kill, case .finished(.stillRunning, _) = store.killStates[process.identity] {
            store.kill(process, signal: .kill)
            return
        }
        switch process.killPolicy {
        case .allowed:
            store.kill(process, signal: signal)
        case .needsConfirmation:
            confirming = PendingKill(process: process, signal: signal)
        case .denied:
            break
        }
    }
}

#if DEBUG
struct PanelView_Previews: PreviewProvider {
    static var previews: some View {
        PanelView().environmentObject(PortStore.preview(PreviewFixtures.ports))
            .previewDisplayName("Ports")
        PanelView().environmentObject(PortStore.preview([]))
            .previewDisplayName("Empty")
        PanelView().environmentObject(PortStore.preview([], scanned: false))
            .previewDisplayName("Scanning")
    }
}
#endif
