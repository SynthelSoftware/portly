import XCTest

@testable import PortlyCore

final class WorkingDirectoryTests: XCTestCase {
    func testOwnWorkingDirectory() throws {
        let summary = try XCTUnwrap(ProcessInfoReader().summary(of: getpid()))
        XCTAssertEqual(summary.workingDirectory, FileManager.default.currentDirectoryPath)
    }

    func testScanCarriesWorkingDirectory() async throws {
        let fd = socket(AF_INET, SOCK_DGRAM, 0)
        XCTAssertGreaterThanOrEqual(fd, 0)
        defer { close(fd) }
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr = in_addr(s_addr: UInt32(0x7F00_0001).bigEndian)
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        let bound = withUnsafeMutablePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { Darwin.bind(fd, $0, length) }
        }
        guard bound == 0 else { throw XCTSkip("bind failed: errno \(errno)") }
        _ = withUnsafeMutablePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { getsockname(fd, $0, &length) }
        }
        let port = UInt16(bigEndian: address.sin_port)

        let rows = await PortScanner().scan()
        let row = try XCTUnwrap(rows.first { $0.port == port && $0.process.identity.pid == getpid() })
        XCTAssertEqual(row.process.workingDirectory, FileManager.default.currentDirectoryPath)
    }
}
