import XCTest

@testable import PortlyCore

final class ScannerDetailsTests: XCTestCase {
    private var descriptors: [Int32] = []

    override func tearDown() {
        descriptors.forEach { close($0) }
        descriptors = []
        super.tearDown()
    }

    private func loopback(port: UInt16) -> sockaddr_in {
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = port.bigEndian
        address.sin_addr = in_addr(s_addr: UInt32(0x7F00_0001).bigEndian)
        return address
    }

    private func call(
        _ fd: Int32, _ address: inout sockaddr_in, _ body: (Int32, UnsafeMutablePointer<sockaddr>) -> Int32
    ) -> Int32 {
        withUnsafeMutablePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { body(fd, $0) }
        }
    }

    private func open(_ type: Int32) -> Int32 {
        let fd = socket(AF_INET, type, 0)
        XCTAssertGreaterThanOrEqual(fd, 0)
        descriptors.append(fd)
        return fd
    }

    /// Binds to an ephemeral loopback port and returns it.
    private func bindLoopback(_ fd: Int32) throws -> UInt16 {
        let size = socklen_t(MemoryLayout<sockaddr_in>.size)
        var address = loopback(port: 0)
        guard call(fd, &address, { Darwin.bind($0, $1, size) }) == 0 else { throw XCTSkip("bind: errno \(errno)") }
        var length = size
        XCTAssertEqual(call(fd, &address) { getsockname($0, $1, &length) }, 0)
        return UInt16(bigEndian: address.sin_port)
    }

    private func ownIdentity() throws -> ProcessIdentity {
        try XCTUnwrap(ProcessInfoReader().identity(of: getpid()))
    }

    func testListenerAndBothEndsOfConnection() async throws {
        let server = open(SOCK_STREAM)
        let port = try bindLoopback(server)
        XCTAssertEqual(listen(server, 1), 0)

        let client = open(SOCK_STREAM)
        var target = loopback(port: port)
        let size = socklen_t(MemoryLayout<sockaddr_in>.size)
        XCTAssertEqual(call(client, &target) { connect($0, $1, size) }, 0)
        let accepted = accept(server, nil, nil)
        XCTAssertGreaterThanOrEqual(accepted, 0)
        descriptors.append(accepted)

        var clientAddress = sockaddr_in()
        var length = size
        XCTAssertEqual(call(client, &clientAddress) { getsockname($0, $1, &length) }, 0)
        let clientPort = UInt16(bigEndian: clientAddress.sin_port)

        let read = await PortScanner().details(of: try ownIdentity())
        let details = try XCTUnwrap(read)
        let connections = details.connections
        XCTAssertTrue(connections.contains(
            Connection(proto: .tcp, localAddress: "127.0.0.1", localPort: port, remoteAddress: nil, remotePort: nil,
                state: .listen)))
        XCTAssertTrue(connections.contains(
            Connection(proto: .tcp, localAddress: "127.0.0.1", localPort: clientPort, remoteAddress: "127.0.0.1",
                remotePort: port, state: .established)))
        XCTAssertTrue(connections.contains(
            Connection(proto: .tcp, localAddress: "127.0.0.1", localPort: port, remoteAddress: "127.0.0.1",
                remotePort: clientPort, state: .established)))
        XCTAssertEqual(details.summary.killPolicy, .denied(.portlyItself))
        XCTAssertEqual(details.parentPID, getppid())
    }

    func testBoundUDPHasNoRemote() async throws {
        let port = try bindLoopback(open(SOCK_DGRAM))
        let read = await PortScanner().details(of: try ownIdentity())
        let details = try XCTUnwrap(read)
        let connection = try XCTUnwrap(details.connections.first { $0.proto == .udp && $0.localPort == port })
        XCTAssertNil(connection.remotePort)
        XCTAssertNil(connection.remoteAddress)
        XCTAssertNil(connection.state)
    }

    func testWrongStartTimeReturnsNil() async throws {
        let me = try ownIdentity()
        let details = await PortScanner().details(of: ProcessIdentity(pid: me.pid, startTime: me.startTime + 1))
        XCTAssertNil(details)
    }

    func testExitedChildReturnsNil() async throws {
        let child = Process()
        child.executableURL = URL(fileURLWithPath: "/bin/sleep")
        child.arguments = ["30"]
        try child.run()
        let identity = try XCTUnwrap(ProcessInfoReader().identity(of: child.processIdentifier))
        child.terminate()
        child.waitUntilExit()

        let details = await PortScanner().details(of: identity)
        XCTAssertNil(details)
    }

    func testDetailsCarrySummaryOfTheRequestedProcess() async throws {
        let me = try ownIdentity()
        let read = await PortScanner().details(of: me)
        let summary = try XCTUnwrap(read).summary
        XCTAssertEqual(summary.identity, me)
        XCTAssertEqual(summary.path, ProcessInfoReader().executablePath(of: getpid()))
        XCTAssertEqual(summary.workingDirectory, FileManager.default.currentDirectoryPath)
        XCTAssertFalse(summary.isLimited)
    }

    func testReaderDetailsFillsConnections() throws {
        let port = try bindLoopback(open(SOCK_DGRAM))
        let details = try XCTUnwrap(ProcessInfoReader().details(of: getpid()))
        XCTAssertTrue(details.connections.contains { $0.proto == .udp && $0.localPort == port })
    }
}
