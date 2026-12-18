import XCTest

@testable import PortlyCore

final class PortScannerIntegrationTests: XCTestCase {
    private var descriptors: [Int32] = []

    override func tearDown() {
        descriptors.forEach { close($0) }
        descriptors = []
        super.tearDown()
    }

    /// Binds to `port` (0 for ephemeral) and returns the bound port.
    private func bind(_ type: Int32, ipv6: Bool, port: UInt16 = 0, listen shouldListen: Bool) throws -> UInt16 {
        let fd = socket(ipv6 ? AF_INET6 : AF_INET, type, 0)
        XCTAssertGreaterThanOrEqual(fd, 0)
        descriptors.append(fd)
        var one: Int32 = 1
        if ipv6 { setsockopt(fd, IPPROTO_IPV6, IPV6_V6ONLY, &one, socklen_t(MemoryLayout<Int32>.size)) }

        var storage = sockaddr_storage()
        var length: socklen_t
        if ipv6 {
            var address = sockaddr_in6()
            address.sin6_family = sa_family_t(AF_INET6)
            address.sin6_port = port.bigEndian
            address.sin6_addr = in6addr_loopback
            length = socklen_t(MemoryLayout<sockaddr_in6>.size)
            withUnsafeBytes(of: address) { raw in
                withUnsafeMutableBytes(of: &storage) { $0.copyMemory(from: raw) }
            }
        } else {
            var address = sockaddr_in()
            address.sin_family = sa_family_t(AF_INET)
            address.sin_port = port.bigEndian
            address.sin_addr = in_addr(s_addr: UInt32(0x7F00_0001).bigEndian)
            length = socklen_t(MemoryLayout<sockaddr_in>.size)
            withUnsafeBytes(of: address) { raw in
                withUnsafeMutableBytes(of: &storage) { $0.copyMemory(from: raw) }
            }
        }
        storage.ss_len = UInt8(length)

        let bound = withUnsafePointer(to: &storage) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { Darwin.bind(fd, $0, length) }
        }
        guard bound == 0 else { throw XCTSkip("bind failed: errno \(errno)") }
        if shouldListen { XCTAssertEqual(listen(fd, 1), 0) }

        let got = withUnsafeMutablePointer(to: &storage) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { getsockname(fd, $0, &length) }
        }
        XCTAssertEqual(got, 0)
        // sin_port and sin6_port sit at the same offset.
        return withUnsafeBytes(of: storage) { UInt16(bigEndian: $0.load(fromByteOffset: 2, as: UInt16.self)) }
    }

    func testFindsLoopbackTCPListenerOwnedByUs() async throws {
        let port = try bind(SOCK_STREAM, ipv6: false, listen: true)
        let rows = await PortScanner().scan()

        let row = try XCTUnwrap(rows.first { $0.port == port && $0.proto == .tcp })
        XCTAssertEqual(row.process.identity.pid, getpid())
        XCTAssertEqual(row.process.identity, ProcessInfoReader().identity(of: getpid()))
        XCTAssertEqual(row.addresses, ["127.0.0.1"])
        XCTAssertEqual(row.state, .listen)
        XCTAssertEqual(row.process.killPolicy, .denied(.portlyItself))
        XCTAssertFalse(row.process.isLimited)
    }

    func testDualStackListenerIsOneRow() async throws {
        let port = try bind(SOCK_STREAM, ipv6: false, listen: true)
        _ = try bind(SOCK_STREAM, ipv6: true, port: port, listen: true)
        let rows = await PortScanner().scan().filter { $0.port == port && $0.proto == .tcp }

        XCTAssertEqual(rows.count, 1)
        XCTAssertEqual(rows.first?.addresses, ["127.0.0.1", "::1"])
    }

    func testFindsBoundUDPSocket() async throws {
        let port = try bind(SOCK_DGRAM, ipv6: false, listen: false)
        let rows = await PortScanner().scan()

        let row = try XCTUnwrap(rows.first { $0.port == port && $0.proto == .udp })
        XCTAssertEqual(row.process.identity.pid, getpid())
        XCTAssertNil(row.state)
    }

    func testIgnoresNonListeningTCPSocket() async throws {
        let port = try bind(SOCK_STREAM, ipv6: false, listen: false)
        let rows = await PortScanner().scan()
        XCTAssertFalse(rows.contains { $0.port == port && $0.process.identity.pid == getpid() })
    }

    func testResultIsSorted() async {
        let rows = await PortScanner().scan()
        XCTAssertEqual(rows, rows.sorted(by: PortMerger.order))
    }
}
