import AppKit
import PortlyCore

@MainActor
final class PortStore: ObservableObject {
    enum KillState: Equatable {
        case inFlight
        /// `politely` is true when the app was asked to quit through AppKit instead of SIGTERM.
        case finished(TerminationResult, politely: Bool)
    }

    @Published private(set) var ports: [ListeningPort] = []
    @Published private(set) var hasScanned = false
    @Published private(set) var killStates: [ProcessIdentity: KillState] = [:]
    /// The process shown in the detail view. Its details are read in the refresh loop, nothing else is.
    @Published private(set) var selected: ProcessSummary?
    /// nil until the first read for the selection; `.some(nil)` once the process has quit.
    @Published private(set) var details: ProcessDetails??

    private let scanner = PortScanner()
    private let terminator = ProcessTerminator()
    private var refreshTask: Task<Void, Never>?
    private var icons: [ProcessIdentity: NSImage?] = [:]

    /// Scanning only happens while the panel is on screen, so the app is idle the rest of the time.
    func setPanelVisible(_ visible: Bool) {
        if visible {
            guard refreshTask == nil else { return }
            startRefreshLoop()
        } else {
            refreshTask?.cancel()
            refreshTask = nil
            icons.removeAll()
        }
    }

    /// Only while the panel is visible; a closed panel stays idle.
    private func restartRefreshLoop() {
        guard let task = refreshTask else { return }
        task.cancel()
        startRefreshLoop()
    }

    private func startRefreshLoop() {
        refreshTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                await self.refresh()
                try? await Task.sleep(for: .seconds(2), tolerance: .milliseconds(500))
            }
        }
    }

    func refresh() async {
        // Right after a selection the detail is waiting on a spinner, so it goes before the full scan.
        let detailsFirst = selected != nil && details == nil
        if detailsFirst {
            await refreshDetails()
        }
        let scanned = await scanner.scan()
        guard !Task.isCancelled else { return }
        if scanned != ports {
            ports = scanned
            prune()
        }
        if !hasScanned { hasScanned = true }
        if !detailsFirst {
            await refreshDetails()
        }
    }

    private func refreshDetails() async {
        guard let identity = selected?.identity else { return }
        let fresh = await scanner.details(of: identity)
        guard !Task.isCancelled, selected?.identity == identity, details != .some(fresh) else { return }
        details = .some(fresh)
    }

    func select(_ process: ProcessSummary?) {
        selected = process
        details = nil
        if process != nil {
            restartRefreshLoop()
        }
    }

    func kill(_ process: ProcessSummary, signal: TerminationSignal = .terminate) {
        let identity = process.identity
        guard killStates[identity] != .inFlight else { return }
        killStates[identity] = .inFlight
        // Created before the terminator's identity check: an NSRunningApplication is bound to one process
        // instance, so a reused PID can never receive the quit request.
        var politeQuit: (@Sendable () async -> Bool)?
        if signal == .terminate, let app = NSRunningApplication(processIdentifier: identity.pid),
            app.activationPolicy != .prohibited
        {
            let box = MainActorApp(app: app)
            politeQuit = { await MainActor.run { box.app.terminate() } }
        }
        Task {
            let result = await terminator.terminate(
                identity, signal: signal, expectedPath: process.path, politeQuit: politeQuit)
            let state = KillState.finished(result, politely: politeQuit != nil)
            killStates[identity] = state
            // Restarting drops any scan that began before the kill, so it cannot bring the row back.
            restartRefreshLoop()
            if result != .stillRunning {
                try? await Task.sleep(for: .seconds(4))
                if killStates[identity] == state {
                    killStates[identity] = nil
                }
            }
        }
    }

    func icon(for process: ProcessSummary) -> NSImage? {
        if let cached = icons[process.identity] {
            return cached
        }
        let icon = NSRunningApplication(processIdentifier: process.identity.pid)?.icon
        icons[process.identity] = .some(icon)
        return icon
    }

    private func prune() {
        let live = Set(ports.map(\.process.identity))
        icons = icons.filter { live.contains($0.key) }
        // The detail view keeps showing its kill result after the process has left the list.
        killStates = killStates.filter {
            live.contains($0.key) || $0.value == .inFlight || $0.key == selected?.identity
        }
    }
}

/// NSRunningApplication is not annotated Sendable in the macOS 13 SDK. The polite-quit closure only touches it
/// inside `MainActor.run`.
private struct MainActorApp: @unchecked Sendable {
    let app: NSRunningApplication
}

extension [ListeningPort] {
    func matching(_ query: String) -> [ListeningPort] {
        let needle = query.trimmingCharacters(in: .whitespaces)
        guard !needle.isEmpty else { return self }
        return filter {
            String($0.port).hasPrefix(needle)
                || $0.process.name.localizedCaseInsensitiveContains(needle)
                || $0.process.folderName?.localizedCaseInsensitiveContains(needle) == true
                || String($0.process.identity.pid).hasPrefix(needle)
        }
    }
}

#if DEBUG
extension PortStore {
    static func preview(_ ports: [ListeningPort], scanned: Bool = true) -> PortStore {
        let store = PortStore()
        store.ports = ports
        store.hasScanned = scanned
        return store
    }
}
#endif
