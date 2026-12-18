import Foundation
import PortlyCore

extension DenyReason {
    var explanation: String {
        switch self {
        case .protectedProcess:
            return "macOS depends on this process, so Portly won’t quit it."
        case .portlyItself:
            return "This is Portly. Use Quit Portly instead."
        case .otherUser:
            return "Owned by another user. Portly can’t quit it without administrator privileges."
        case .limitedInfo:
            return "Portly couldn’t read enough about this process to quit it safely."
        }
    }
}

extension ConfirmReason {
    func message(for name: String) -> String {
        switch self {
        case .systemProcess:
            return "“\(name)” is part of macOS. Quitting it may make your Mac unstable until it restarts."
        case .appleSigned:
            return "“\(name)” is an Apple app. Any unsaved changes in it may be lost."
        }
    }
}

extension TerminationResult {
    /// nil for results that need no message: the row either disappears or offers Force Quit.
    var message: String? {
        switch self {
        case .terminated, .stillRunning:
            return nil
        case .notFound:
            return "Already quit."
        case .pidReused:
            return "The process changed since the last scan. Nothing was sent."
        case .protected:
            return "Protected process. Nothing was sent."
        case .permissionDenied:
            return "Permission denied."
        case .failed(let code):
            return "Couldn’t quit: \(String(cString: strerror(code)))."
        }
    }
}

extension ListeningPort {
    var addressList: String {
        addresses.joined(separator: ", ")
    }

    /// Loopback-only ports are the common case for a dev server; a wildcard or LAN address is what's worth
    /// noticing, because the port is reachable from the network.
    var isReachable: Bool {
        addresses.contains { !($0.hasPrefix("127.") || $0 == "::1" || $0.hasSuffix("%lo0")) }
    }

    var accessibilityDescription: String {
        var parts = ["Port \(port)"]
        if proto == .udp {
            parts.append("UDP")
        }
        parts.append(process.name)
        if let folder = process.folderName {
            parts.append("in \(folder)")
        }
        parts.append("PID \(process.identity.pid)")
        if isReachable {
            parts.append("on \(addresses.map { $0 == "*" ? "all addresses" : $0 }.joined(separator: ", "))")
        }
        if process.isLimited {
            parts.append("limited info")
        }
        return parts.joined(separator: ", ")
    }
}

extension PortStore.KillState {
    var message: String? {
        guard case .finished(let result, let politely) = self else { return nil }
        if result == .stillRunning {
            return politely ? "Still running. It may be waiting for you to save changes." : "Still running."
        }
        return result.message
    }
}

extension TCPState {
    var displayName: String {
        switch self {
        case .closed: return "Closed"
        case .listen: return "Listening"
        case .synSent: return "SYN Sent"
        case .synReceived: return "SYN Received"
        case .established: return "Established"
        case .closeWait: return "Close Wait"
        case .finWait1: return "FIN Wait 1"
        case .closing: return "Closing"
        case .lastAck: return "Last ACK"
        case .finWait2: return "FIN Wait 2"
        case .timeWait: return "Time Wait"
        }
    }
}

extension Connection {
    var local: String {
        Self.endpoint(localAddress, localPort)
    }

    var remote: String? {
        guard let remoteAddress, let remotePort else { return nil }
        return Self.endpoint(remoteAddress, remotePort)
    }

    var accessibilityDescription: String {
        var text = "\(proto.rawValue), \(Self.spoken(localAddress)) port \(localPort)"
        if let remoteAddress, let remotePort {
            text += " to \(Self.spoken(remoteAddress)) port \(remotePort)"
        }
        if let state {
            text += ", \(state.displayName.lowercased())"
        }
        return text
    }

    private static func endpoint(_ address: String, _ port: UInt16) -> String {
        address.contains(":") ? "[\(address)]:\(port)" : "\(address):\(port)"
    }

    private static func spoken(_ address: String) -> String {
        address == "*" ? "all addresses" : address
    }
}

extension ProcessSummary {
    /// The project folder a developer recognises, such as "my-app". nil for "/", which daemons use and which
    /// says nothing about the process.
    var folderName: String? {
        guard let workingDirectory, workingDirectory != "/" else { return nil }
        return (workingDirectory as NSString).lastPathComponent
    }

    var abbreviatedFolder: String? {
        workingDirectory.map { ($0 as NSString).abbreviatingWithTildeInPath }
    }
}
