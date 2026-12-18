import Darwin

public actor PortScanner {
    private struct CachedPolicy {
        let path: String?
        let policy: KillPolicy
    }

    /// Inode and mtime catch a binary replaced in place, such as a rebuilt dev server at the same path.
    private struct BinaryKey: Hashable {
        let path: String
        let inode: UInt64
        let mtime: Int
        let mtimeNanos: Int
    }

    private let reader: ProcessInfoReader
    private var policies: [ProcessIdentity: CachedPolicy] = [:]
    /// Separate from `policies` because the signature check dominates scan cost and is shared by every process
    /// running the same binary, including each restart of a dev server.
    private var appleSigned: [BinaryKey: Bool] = [:]

    public init(reader: ProcessInfoReader = ProcessInfoReader()) {
        self.reader = reader
    }

    /// TCP sockets in LISTEN plus UDP sockets with a non-zero local port, for every process we can read.
    /// Sorted by port, then protocol (TCP first), then PID. Duplicate file descriptors are collapsed.
    public func scan() -> [ListeningPort] {
        var records: [SocketRecord] = []
        var summaries: [pid_t: ProcessSummary] = [:]
        var seen: [ProcessIdentity: CachedPolicy] = [:]
        var seenSigned: [BinaryKey: Bool] = [:]

        for pid in LibProc.allPIDs() {
            // Identity is read before and after the sockets so a PID reused in between is dropped rather than
            // attributing one process's ports to another.
            guard let identity = reader.identity(of: pid) else { continue }
            let sockets = LibProc.sockets(of: pid).compactMap { SocketRecord(pid: pid, info: $0) }
            guard !sockets.isEmpty, let basics = reader.basics(of: pid), basics.identity == identity else { continue }
            let policy = policy(for: basics, signatures: &seenSigned)
            seen[basics.identity] = policy
            summaries[pid] = basics.summary(policy: policy.policy)
            records += sockets
        }

        policies = seen
        appleSigned = seenSigned
        return PortMerger.merge(records, summaries: summaries)
    }

    /// nil when the process has exited or the PID now belongs to a different process. The kill policy comes
    /// from the scan cache when identity and path still match, so opening a detail costs no signature check.
    public func details(of identity: ProcessIdentity) -> ProcessDetails? {
        guard reader.identity(of: identity.pid) == identity else { return nil }
        let sockets = LibProc.sockets(of: identity.pid)
        guard let basics = reader.basics(of: identity.pid), basics.identity == identity else { return nil }
        // Scratch dictionary: reading a detail must not prune or replace the caches the scan owns.
        var scratch: [BinaryKey: Bool] = [:]
        return reader.details(basics, policy: policy(for: basics, signatures: &scratch).policy, sockets: sockets)
    }

    /// Keyed by identity plus path because `exec` replaces the image without changing PID or start time.
    private func policy(for basics: ProcessBasics, signatures seen: inout [BinaryKey: Bool]) -> CachedPolicy {
        if let cached = policies[basics.identity], cached.path == basics.path {
            // Keep the binary's entry alive too, so a later restart of this process still finds it.
            if let path = basics.path, let key = binaryKey(path), let signed = appleSigned[key] { seen[key] = signed }
            return cached
        }
        let policy = KillPolicyRules.evaluate(basics, ownPID: getpid(), ownUID: getuid()) { path in
            guard let key = binaryKey(path) else { return KillPolicyRules.isAppleSigned(path: path) }
            let signed = seen[key] ?? appleSigned[key] ?? KillPolicyRules.isAppleSigned(path: path)
            seen[key] = signed
            return signed
        }
        return CachedPolicy(path: basics.path, policy: policy)
    }

    private func binaryKey(_ path: String) -> BinaryKey? {
        var info = stat()
        guard stat(path, &info) == 0 else { return nil }
        return BinaryKey(
            path: path, inode: UInt64(info.st_ino), mtime: info.st_mtimespec.tv_sec,
            mtimeNanos: info.st_mtimespec.tv_nsec)
    }
}
