import Darwin

/// One socket file descriptor as read from libproc, before rows are merged per process and port.
struct SocketRecord: Hashable, Sendable {
    let pid: pid_t
    let proto: TransportProtocol
    let port: UInt16
    /// Display form from `AddressFormatter`.
    let address: String
    let state: TCPState?
}

extension SocketRecord {
    /// nil for sockets the default view does not show: non-IP, non-TCP/UDP, TCP not listening, UDP unbound.
    init?(pid: pid_t, info: socket_fdinfo) {
        let psi = info.psi
        guard psi.soi_family == AF_INET || psi.soi_family == AF_INET6 else { return nil }

        let ini: in_sockinfo
        switch Int(psi.soi_kind) {
        case SOCKINFO_TCP:
            guard TCPState(tsiState: psi.soi_proto.pri_tcp.tcpsi_state) == .listen else { return nil }
            ini = psi.soi_proto.pri_tcp.tcpsi_ini
            self.proto = .tcp
            self.state = .listen
        case SOCKINFO_IN where psi.soi_protocol == IPPROTO_UDP:
            ini = psi.soi_proto.pri_in
            self.proto = .udp
            self.state = nil
        default:
            return nil
        }

        // The port is stored in network byte order in the low 16 bits of an Int32.
        let port = UInt16(bigEndian: UInt16(truncatingIfNeeded: ini.insi_lport))
        guard port != 0 else { return nil }

        self.pid = pid
        self.port = port
        self.address = AddressFormatter.format(ini, foreign: false)
    }
}

extension Connection {
    /// nil for non-IP sockets, protocols other than TCP and UDP, unmapped TCP states and port 0.
    init?(info: socket_fdinfo) {
        let psi = info.psi
        guard psi.soi_family == AF_INET || psi.soi_family == AF_INET6 else { return nil }

        let ini: in_sockinfo
        let proto: TransportProtocol
        let state: TCPState?
        switch Int(psi.soi_kind) {
        case SOCKINFO_TCP:
            guard let mapped = TCPState(tsiState: psi.soi_proto.pri_tcp.tcpsi_state) else { return nil }
            ini = psi.soi_proto.pri_tcp.tcpsi_ini
            proto = .tcp
            state = mapped
        case SOCKINFO_IN where psi.soi_protocol == IPPROTO_UDP:
            ini = psi.soi_proto.pri_in
            proto = .udp
            state = nil
        default:
            return nil
        }

        let localPort = UInt16(bigEndian: UInt16(truncatingIfNeeded: ini.insi_lport))
        guard localPort != 0 else { return nil }
        let remotePort = UInt16(bigEndian: UInt16(truncatingIfNeeded: ini.insi_fport))
        let remoteIsEmpty = remotePort == 0 && withUnsafeBytes(of: ini.insi_faddr) { $0.allSatisfy { $0 == 0 } }

        self.init(
            proto: proto, localAddress: AddressFormatter.format(ini, foreign: false), localPort: localPort,
            remoteAddress: remoteIsEmpty ? nil : AddressFormatter.format(ini, foreign: true),
            remotePort: remoteIsEmpty ? nil : remotePort, state: state)
    }

    /// Collapsed and in the order documented on `ProcessDetails.connections`.
    static func list(from sockets: [socket_fdinfo]) -> [Connection] {
        Set(sockets.compactMap(Connection.init(info:))).sorted { lhs, rhs in
            let left = (lhs.remoteAddress == nil ? 0 : 1, lhs.localPort, lhs.proto == .tcp ? 0 : 1)
            let right = (rhs.remoteAddress == nil ? 0 : 1, rhs.localPort, rhs.proto == .tcp ? 0 : 1)
            if left != right { return left < right }
            if lhs.remoteAddress != rhs.remoteAddress { return (lhs.remoteAddress ?? "") < (rhs.remoteAddress ?? "") }
            if lhs.remotePort != rhs.remotePort { return (lhs.remotePort ?? 0) < (rhs.remotePort ?? 0) }
            // Not part of the documented order; only makes the result deterministic for IPv4/IPv6 twins.
            return lhs.localAddress < rhs.localAddress
        }
    }
}

extension TCPState {
    /// nil for TSI_S_RESERVED and anything unknown.
    init?(tsiState: Int32) {
        switch tsiState {
        case TSI_S_CLOSED: self = .closed
        case TSI_S_LISTEN: self = .listen
        case TSI_S_SYN_SENT: self = .synSent
        case TSI_S_SYN_RECEIVED: self = .synReceived
        case TSI_S_ESTABLISHED: self = .established
        case TSI_S__CLOSE_WAIT: self = .closeWait
        case TSI_S_FIN_WAIT_1: self = .finWait1
        case TSI_S_CLOSING: self = .closing
        case TSI_S_LAST_ACK: self = .lastAck
        case TSI_S_FIN_WAIT_2: self = .finWait2
        case TSI_S_TIME_WAIT: self = .timeWait
        default: return nil
        }
    }
}
