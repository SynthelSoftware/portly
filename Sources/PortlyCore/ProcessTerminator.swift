import Darwin

public enum TerminationSignal: Sendable {
    case terminate  // SIGTERM
    case kill  // SIGKILL, offered to the user as Force Quit

    var value: Int32 {
        switch self {
        case .terminate: return SIGTERM
        case .kill: return SIGKILL
        }
    }
}

public enum TerminationResult: Hashable, Sendable {
    case terminated
    /// Still alive after the timeout. The UI offers Force Quit.
    case stillRunning
    case notFound
    /// The PID exists but its start time differs from the scanned one, or `expectedPath` no longer matches.
    /// Nothing was signalled.
    case pidReused
    /// Denylisted or Portly itself. Nothing was signalled.
    case protected
    /// `kill` returned `EPERM`.
    case permissionDenied
    case failed(errno: Int32)
}

public struct ProcessTerminator: Sendable {
    private let reader: ProcessInfoReader

    public init(reader: ProcessInfoReader = ProcessInfoReader()) {
        self.reader = reader
    }

    public func terminate(
        _ identity: ProcessIdentity, signal: TerminationSignal = .terminate, timeout: Duration = .seconds(3),
        expectedPath: String? = nil, politeQuit: (@Sendable () async -> Bool)? = nil
    ) async -> TerminationResult {
        let pid = identity.pid
        if pid <= 1 || pid == getpid() { return .protected }

        // Name and path are read first so that the identity comparison is the last syscall before the signal; a
        // PID reused after these reads still fails the comparison.
        let path = reader.executablePath(of: pid)
        let isProtected = KillPolicyRules.isProtected(pid: pid, name: reader.processName(of: pid), path: path)

        guard let current = reader.identity(of: pid) else { return .notFound }
        guard current == identity else { return .pidReused }
        // exec keeps PID and start time, so only the path shows that the scanned binary was replaced.
        if let expectedPath, expectedPath != path { return .pidReused }
        if isProtected { return .protected }

        var delivered = false
        if signal == .terminate, let politeQuit {
            delivered = await politeQuit()
            // A refused polite quit usually means the app already exited, and the PID may have been reused
            // during the await; the earlier identity check no longer covers the fallback signal.
            if !delivered && isGone(identity) { return .terminated }
        }
        if !delivered, kill(pid, signal.value) != 0 {
            let code = errno
            switch code {
            case ESRCH: return .notFound
            case EPERM: return .permissionDenied
            default: return .failed(errno: code)
            }
        }

        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: timeout)
        while true {
            if isGone(identity) { return .terminated }
            if clock.now >= deadline { return .stillRunning }
            do {
                try await Task.sleep(for: .milliseconds(100))
            } catch {
                // Cancelled: report what is true right now rather than waiting out the timeout.
                return isGone(identity) ? .terminated : .stillRunning
            }
        }
    }

    /// A zombie has already exited; it only lingers until its parent reaps it.
    private func isGone(_ identity: ProcessIdentity) -> Bool {
        guard let info = reader.bsdInfo(of: identity.pid) else { return true }
        return info.identity != identity || info.isZombie
    }
}
