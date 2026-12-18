import XCTest

@testable import PortlyCore

final class ListenerLifecycleTests: XCTestCase {
    func testClosedListenerDisappearsOnRescan() async throws {
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        XCTAssertGreaterThanOrEqual(fd, 0)
        var open = true
        defer { if open { close(fd) } }

        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr = in_addr(s_addr: UInt32(0x7F00_0001).bigEndian)
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        let bound = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { Darwin.bind(fd, $0, length) }
        }
        guard bound == 0 else { throw XCTSkip("bind failed: errno \(errno)") }
        XCTAssertEqual(listen(fd, 1), 0)
        _ = withUnsafeMutablePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { getsockname(fd, $0, &length) }
        }
        let port = UInt16(bigEndian: address.sin_port)

        // One scanner for both passes, so a stale policy or summary cache would show up here too.
        let scanner = PortScanner()
        let ours: (ListeningPort) -> Bool = {
            $0.port == port && $0.proto == .tcp && $0.process.identity.pid == getpid()
        }

        let before = await scanner.scan()
        XCTAssertTrue(before.contains(where: ours))

        close(fd)
        open = false
        let after = await scanner.scan()
        XCTAssertFalse(after.contains(where: ours))
    }
}
