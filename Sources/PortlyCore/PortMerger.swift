import Darwin

enum PortMerger {
    private struct Key: Hashable {
        let pid: pid_t
        let proto: TransportProtocol
        let port: UInt16
    }

    /// Collapses duplicate descriptors and dual-stack sockets into one row per process, protocol and port.
    /// Records whose PID has no summary are dropped: the process exited before it could be described.
    static func merge(_ records: [SocketRecord], summaries: [pid_t: ProcessSummary]) -> [ListeningPort] {
        var addresses: [Key: Set<String>] = [:]
        for record in records where summaries[record.pid] != nil {
            addresses[Key(pid: record.pid, proto: record.proto, port: record.port), default: []]
                .insert(record.address)
        }

        let rows = addresses.compactMap { key, set -> ListeningPort? in
            guard let summary = summaries[key.pid] else { return nil }
            return ListeningPort(
                port: key.port, proto: key.proto, addresses: AddressFormatter.sorted(set),
                state: key.proto == .tcp ? .listen : nil, process: summary)
        }
        return rows.sorted(by: order)
    }

    static func order(_ lhs: ListeningPort, _ rhs: ListeningPort) -> Bool {
        if lhs.port != rhs.port { return lhs.port < rhs.port }
        if lhs.proto != rhs.proto { return lhs.proto == .tcp }
        return lhs.process.identity.pid < rhs.process.identity.pid
    }
}
