import Foundation

/// A PID alone is not an identity: PIDs are reused. The start time makes it one.
public struct ProcessIdentity: Hashable, Sendable {
    public let pid: pid_t
    /// Microseconds since 1970, from `pbi_start_tvsec` and `pbi_start_tvusec`.
    public let startTime: UInt64

    public init(pid: pid_t, startTime: UInt64) {
        self.pid = pid
        self.startTime = startTime
    }
}

public enum TransportProtocol: String, Hashable, Sendable, CaseIterable {
    case tcp = "TCP"
    case udp = "UDP"
}

public enum TCPState: Hashable, Sendable {
    case closed, listen, synSent, synReceived, established, closeWait
    case finWait1, closing, lastAck, finWait2, timeWait
}

public enum ConfirmReason: Hashable, Sendable {
    /// Runs from /System, /usr (not /usr/local), /bin, /sbin or /Library/Apple.
    case systemProcess
    /// Signed by Apple but installed elsewhere, such as Safari or Xcode.
    case appleSigned
}

public enum DenyReason: Hashable, Sendable {
    /// PID 0 or 1, kernel_task, launchd, WindowServer, loginwindow, coreaudiod, securityd.
    case protectedProcess
    case portlyItself
    /// Owned by another user or root; we cannot signal it without privileges.
    case otherUser
    /// We could not read enough to identify the process safely.
    case limitedInfo
}

public enum KillPolicy: Hashable, Sendable {
    case allowed
    case needsConfirmation(ConfirmReason)
    case denied(DenyReason)
}

public struct ProcessSummary: Hashable, Sendable {
    public let identity: ProcessIdentity
    /// `proc_name`, falling back to the last path component, then "PID <n>".
    public let name: String
    /// `proc_pidpath`; nil when unreadable.
    public let path: String?
    /// nil when `PROC_PIDTBSDINFO` was unreadable.
    public let uid: uid_t?
    /// True when path or BSD info could not be read. The UI shows "Limited info".
    public let isLimited: Bool
    /// Computed off the main actor during the scan and cached per identity.
    public let killPolicy: KillPolicy
    /// The process's current directory, which tells apart several `node` or `python` servers. nil when unreadable.
    public let workingDirectory: String?

    public init(
        identity: ProcessIdentity, name: String, path: String?, uid: uid_t?, isLimited: Bool,
        killPolicy: KillPolicy, workingDirectory: String? = nil
    ) {
        self.identity = identity
        self.name = name
        self.path = path
        self.uid = uid
        self.isLimited = isLimited
        self.killPolicy = killPolicy
        self.workingDirectory = workingDirectory
    }
}

public struct ListeningPort: Identifiable, Hashable, Sendable {
    public struct ID: Hashable, Sendable {
        public let process: ProcessIdentity
        public let proto: TransportProtocol
        public let port: UInt16
    }

    /// Stable across scans for as long as the same process holds the same port.
    public var id: ID { ID(process: process.identity, proto: proto, port: port) }
    public let port: UInt16
    public let proto: TransportProtocol
    /// Display form, sorted, wildcard first: "*", "127.0.0.1", "::1", "fe80::1%lo0".
    /// IPv4 and IPv6 sockets of one process on one port are merged into one row; `0.0.0.0` and `::` both
    /// become a single "*". IPv4-mapped IPv6 addresses are shown as IPv4.
    public let addresses: [String]
    /// `.listen` for TCP rows, nil for UDP.
    public let state: TCPState?
    public let process: ProcessSummary

    public init(
        port: UInt16, proto: TransportProtocol, addresses: [String], state: TCPState?, process: ProcessSummary
    ) {
        self.port = port
        self.proto = proto
        self.addresses = addresses
        self.state = state
        self.process = process
    }
}

/// One socket a process holds, for the detail view. Listeners are included with `state == .listen`.
public struct Connection: Hashable, Sendable {
    public let proto: TransportProtocol
    /// Display form from the same formatter as `ListeningPort.addresses`: "*", "127.0.0.1", "::1".
    public let localAddress: String
    public let localPort: UInt16
    /// nil for listeners and unconnected UDP.
    public let remoteAddress: String?
    public let remotePort: UInt16?
    /// nil for UDP.
    public let state: TCPState?

    public init(
        proto: TransportProtocol, localAddress: String, localPort: UInt16, remoteAddress: String?,
        remotePort: UInt16?, state: TCPState?
    ) {
        self.proto = proto
        self.localAddress = localAddress
        self.localPort = localPort
        self.remoteAddress = remoteAddress
        self.remotePort = remotePort
        self.state = state
    }
}

public struct ProcessDetails: Hashable, Sendable {
    public let summary: ProcessSummary
    public let parentPID: pid_t?
    /// `getpwuid`; nil when the uid has no passwd entry or is unknown.
    public let userName: String?
    /// Every TCP and UDP socket with a non-zero local port. Identical descriptors are collapsed; IPv4 and
    /// IPv6 listeners stay separate entries. Sorted: listeners and unconnected UDP first, then by local
    /// port, protocol (TCP first), remote address, remote port.
    public let connections: [Connection]
    public var startDate: Date {
        Date(timeIntervalSince1970: TimeInterval(summary.identity.startTime) / 1_000_000)
    }

    public init(summary: ProcessSummary, parentPID: pid_t?, userName: String?, connections: [Connection] = []) {
        self.summary = summary
        self.parentPID = parentPID
        self.userName = userName
        self.connections = connections
    }
}
