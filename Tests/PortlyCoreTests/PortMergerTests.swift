import XCTest

@testable import PortlyCore

final class PortMergerTests: XCTestCase {
    private func summary(_ pid: pid_t, start: UInt64 = 1_000) -> ProcessSummary {
        ProcessSummary(
            identity: ProcessIdentity(pid: pid, startTime: start), name: "proc\(pid)", path: "/tmp/proc\(pid)",
            uid: 501, isLimited: false, killPolicy: .allowed)
    }

    private func tcp(_ pid: pid_t, _ port: UInt16, _ address: String) -> SocketRecord {
        SocketRecord(pid: pid, proto: .tcp, port: port, address: address, state: .listen)
    }

    private func udp(_ pid: pid_t, _ port: UInt16, _ address: String) -> SocketRecord {
        SocketRecord(pid: pid, proto: .udp, port: port, address: address, state: nil)
    }

    func testDualStackWildcardCollapsesToOneRow() {
        let rows = PortMerger.merge([tcp(10, 8080, "*"), tcp(10, 8080, "*")], summaries: [10: summary(10)])
        XCTAssertEqual(rows.count, 1)
        XCTAssertEqual(rows[0].addresses, ["*"])
        XCTAssertEqual(rows[0].state, .listen)
    }

    func testDualStackLoopbackCarriesBothAddresses() {
        let rows = PortMerger.merge(
            [tcp(10, 3000, "::1"), tcp(10, 3000, "127.0.0.1")], summaries: [10: summary(10)])
        XCTAssertEqual(rows.map(\.addresses), [["127.0.0.1", "::1"]])
    }

    func testDuplicateDescriptorsCollapse() {
        let records = Array(repeating: tcp(10, 5432, "127.0.0.1"), count: 4)
        XCTAssertEqual(PortMerger.merge(records, summaries: [10: summary(10)]).count, 1)
    }

    func testRowsSplitByProcessAndProtocol() {
        let records = [tcp(20, 53, "*"), udp(10, 53, "*"), tcp(10, 53, "*"), udp(10, 53, "127.0.0.1")]
        let rows = PortMerger.merge(records, summaries: [10: summary(10), 20: summary(20)])
        XCTAssertEqual(rows.map(\.process.identity.pid), [10, 20, 10])
        XCTAssertEqual(rows.map(\.proto), [.tcp, .tcp, .udp])
        XCTAssertEqual(rows[2].addresses, ["*", "127.0.0.1"])
        XCTAssertNil(rows[2].state)
    }

    func testSortedByPortFirst() {
        let records = [udp(1, 9000, "*"), tcp(2, 80, "*"), tcp(3, 443, "*")]
        let rows = PortMerger.merge(records, summaries: [1: summary(1), 2: summary(2), 3: summary(3)])
        XCTAssertEqual(rows.map(\.port), [80, 443, 9000])
    }

    func testRecordsWithoutSummaryAreDropped() {
        let rows = PortMerger.merge([tcp(10, 80, "*"), tcp(11, 81, "*")], summaries: [10: summary(10)])
        XCTAssertEqual(rows.map(\.port), [80])
    }

    func testIDIsStableAcrossScans() {
        let first = PortMerger.merge([tcp(10, 80, "*")], summaries: [10: summary(10)])
        let second = PortMerger.merge([tcp(10, 80, "::1"), tcp(10, 80, "*")], summaries: [10: summary(10)])
        XCTAssertEqual(first[0].id, second[0].id)

        let restarted = PortMerger.merge([tcp(10, 80, "*")], summaries: [10: summary(10, start: 2_000)])
        XCTAssertNotEqual(first[0].id, restarted[0].id)
    }
}
