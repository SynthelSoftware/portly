#if DEBUG
import Foundation
import PortlyCore

enum PreviewFixtures {
    static let ports: [ListeningPort] = [
        port(3000, .tcp, ["127.0.0.1", "::1"], process(4821, "node", .allowed)),
        port(5000, .tcp, ["*"], process(612, "ControlCenter", .needsConfirmation(.systemProcess))),
        port(5353, .udp, ["*"], process(388, "mDNSResponder", .denied(.otherUser), limited: true)),
        port(8080, .tcp, ["*"], process(9120, "python3.12", .allowed)),
    ]

    private static func process(
        _ pid: pid_t, _ name: String, _ policy: KillPolicy, limited: Bool = false
    ) -> ProcessSummary {
        ProcessSummary(
            identity: ProcessIdentity(pid: pid, startTime: 1_700_000_000_000_000),
            name: name, path: limited ? nil : "/usr/local/bin/\(name)", uid: limited ? nil : 501,
            isLimited: limited, killPolicy: policy, workingDirectory: limited ? nil : "/Users/appleseed/my-app")
    }

    private static func port(
        _ number: UInt16, _ proto: TransportProtocol, _ addresses: [String], _ process: ProcessSummary
    ) -> ListeningPort {
        ListeningPort(
            port: number, proto: proto, addresses: addresses, state: proto == .tcp ? .listen : nil,
            process: process)
    }
}

extension PreviewFixtures {
    static let details = ProcessDetails(
        summary: ports[0].process, parentPID: 1, userName: "appleseed",
        connections: [
            Connection(
                proto: .tcp, localAddress: "127.0.0.1", localPort: 3000, remoteAddress: nil, remotePort: nil,
                state: .listen),
            Connection(
                proto: .tcp, localAddress: "::1", localPort: 3000, remoteAddress: nil, remotePort: nil,
                state: .listen),
            Connection(
                proto: .tcp, localAddress: "127.0.0.1", localPort: 3000, remoteAddress: "127.0.0.1",
                remotePort: 52144, state: .established),
        ])
}
#endif
