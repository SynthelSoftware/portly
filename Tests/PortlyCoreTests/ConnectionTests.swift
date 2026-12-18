import XCTest

@testable import PortlyCore

final class TCPStateMappingTests: XCTestCase {
    func testTable() {
        let expected: [TCPState] = [
            .closed, .listen, .synSent, .synReceived, .established, .closeWait, .finWait1, .closing, .lastAck,
            .finWait2, .timeWait,
        ]
        for (raw, state) in expected.enumerated() {
            XCTAssertEqual(TCPState(tsiState: Int32(raw)), state, "\(raw)")
        }
        XCTAssertNil(TCPState(tsiState: TSI_S_RESERVED))
        XCTAssertNil(TCPState(tsiState: 11))
        XCTAssertNil(TCPState(tsiState: -1))
    }
}

final class ConnectionParsingTests: XCTestCase {
    private func ipv4(_ a: UInt8, _ b: UInt8, _ c: UInt8, _ d: UInt8) -> in_addr {
        in_addr(s_addr: (UInt32(a) << 24 | UInt32(b) << 16 | UInt32(c) << 8 | UInt32(d)).bigEndian)
    }

    private func ipv6(_ bytes: [UInt8]) -> in6_addr {
        var address = in6_addr()
        withUnsafeMutableBytes(of: &address) { $0.copyBytes(from: bytes) }
        return address
    }

    private func tcp(
        state: Int32, local: UInt16, remote: UInt16 = 0, ipv4 isIPv4: Bool = true,
        configure: (inout in_sockinfo) -> Void = { _ in }
    ) -> socket_fdinfo {
        var info = socket_fdinfo()
        info.psi.soi_family = isIPv4 ? AF_INET : AF_INET6
        info.psi.soi_kind = Int32(SOCKINFO_TCP)
        info.psi.soi_protocol = IPPROTO_TCP
        info.psi.soi_proto.pri_tcp.tcpsi_state = state
        var ini = in_sockinfo()
        ini.insi_vflag = UInt8(isIPv4 ? INI_IPV4 : INI_IPV6)
        ini.insi_lport = Int32(local.bigEndian)
        ini.insi_fport = Int32(remote.bigEndian)
        configure(&ini)
        info.psi.soi_proto.pri_tcp.tcpsi_ini = ini
        return info
    }

    private func udp(local: UInt16, remote: UInt16 = 0, configure: (inout in_sockinfo) -> Void = { _ in })
        -> socket_fdinfo
    {
        var info = socket_fdinfo()
        info.psi.soi_family = AF_INET
        info.psi.soi_kind = Int32(SOCKINFO_IN)
        info.psi.soi_protocol = IPPROTO_UDP
        var ini = in_sockinfo()
        ini.insi_vflag = UInt8(INI_IPV4)
        ini.insi_lport = Int32(local.bigEndian)
        ini.insi_fport = Int32(remote.bigEndian)
        configure(&ini)
        info.psi.soi_proto.pri_in = ini
        return info
    }

    func testListener() {
        let connection = Connection(info: tcp(state: TSI_S_LISTEN, local: 8080))
        XCTAssertEqual(
            connection,
            Connection(proto: .tcp, localAddress: "*", localPort: 8080, remoteAddress: nil, remotePort: nil,
                state: .listen))
    }

    func testEstablishedIPv4() {
        let info = tcp(state: TSI_S_ESTABLISHED, local: 52144, remote: 3000) {
            $0.insi_laddr.ina_46.i46a_addr4 = self.ipv4(127, 0, 0, 1)
            $0.insi_faddr.ina_46.i46a_addr4 = self.ipv4(10, 0, 0, 2)
        }
        XCTAssertEqual(
            Connection(info: info),
            Connection(proto: .tcp, localAddress: "127.0.0.1", localPort: 52144, remoteAddress: "10.0.0.2",
                remotePort: 3000, state: .established))
    }

    func testEstablishedIPv6WithScope() {
        let index = if_nametoindex("lo0")
        let info = tcp(state: TSI_S_ESTABLISHED, local: 443, remote: 60000, ipv4: false) {
            $0.insi_laddr.ina_6 = self.ipv6([0xfe, 0x80] + [UInt8](repeating: 0, count: 13) + [1])
            $0.insi_faddr.ina_6 = self.ipv6([0xfe, 0x80] + [UInt8](repeating: 0, count: 13) + [2])
            $0.insi_v6.in6_ifindex = UInt16(index)
        }
        let connection = Connection(info: info)
        XCTAssertEqual(connection?.localAddress, "fe80::1%lo0")
        XCTAssertEqual(connection?.remoteAddress, "fe80::2%lo0")
        XCTAssertEqual(connection?.remotePort, 60000)
    }

    func testUnconnectedAndConnectedUDP() {
        let unconnected = Connection(info: udp(local: 5353))
        XCTAssertEqual(unconnected?.localAddress, "*")
        XCTAssertNil(unconnected?.remoteAddress)
        XCTAssertNil(unconnected?.remotePort)
        XCTAssertNil(unconnected?.state)

        let connected = Connection(info: udp(local: 50000, remote: 53) {
            $0.insi_faddr.ina_46.i46a_addr4 = self.ipv4(192, 168, 1, 1)
        })
        XCTAssertEqual(connected?.remoteAddress, "192.168.1.1")
        XCTAssertEqual(connected?.remotePort, 53)
    }

    func testRejected() {
        var unix = tcp(state: TSI_S_ESTABLISHED, local: 80)
        unix.psi.soi_family = AF_UNIX
        XCTAssertNil(Connection(info: unix))
        XCTAssertNil(Connection(info: tcp(state: TSI_S_LISTEN, local: 0)))
        XCTAssertNil(Connection(info: udp(local: 0)))
        XCTAssertNil(Connection(info: tcp(state: TSI_S_RESERVED, local: 80)))
    }

    func testListCollapsesAndSorts() {
        let listener = tcp(state: TSI_S_LISTEN, local: 3000)
        let client = tcp(state: TSI_S_ESTABLISHED, local: 3000, remote: 51000) {
            $0.insi_laddr.ina_46.i46a_addr4 = self.ipv4(127, 0, 0, 1)
            $0.insi_faddr.ina_46.i46a_addr4 = self.ipv4(127, 0, 0, 1)
        }
        let outbound = tcp(state: TSI_S_ESTABLISHED, local: 2000, remote: 443) {
            $0.insi_faddr.ina_46.i46a_addr4 = self.ipv4(1, 1, 1, 1)
        }
        let list = Connection.list(from: [client, outbound, udp(local: 9000), listener, listener, client])
        XCTAssertEqual(list.map(\.localPort), [3000, 9000, 2000, 3000])
        XCTAssertEqual(list.map(\.state), [.listen, nil, .established, .established])
    }
}
