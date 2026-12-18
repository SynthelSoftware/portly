import XCTest

@testable import PortlyCore

final class AddressFormatterTests: XCTestCase {
    func testIPv4() {
        XCTAssertEqual(AddressFormatter.format(ipv4Bytes: [0, 0, 0, 0]), "*")
        XCTAssertEqual(AddressFormatter.format(ipv4Bytes: [127, 0, 0, 1]), "127.0.0.1")
        XCTAssertEqual(AddressFormatter.format(ipv4Bytes: [192, 168, 1, 20]), "192.168.1.20")
    }

    func testIPv4FromNetworkOrderStruct() {
        let address = in_addr(s_addr: UInt32(0x7F00_0001).bigEndian)
        XCTAssertEqual(AddressFormatter.format(ipv4: address), "127.0.0.1")
    }

    func testIPv6WildcardAndLoopback() {
        XCTAssertEqual(AddressFormatter.format(ipv6Bytes: [UInt8](repeating: 0, count: 16), scope: 0), "*")
        XCTAssertEqual(AddressFormatter.format(ipv6Bytes: [UInt8](repeating: 0, count: 15) + [1], scope: 0), "::1")
    }

    func testIPv4MappedShownAsIPv4() {
        let mapped = [UInt8](repeating: 0, count: 10) + [0xff, 0xff, 127, 0, 0, 1]
        XCTAssertEqual(AddressFormatter.format(ipv6Bytes: mapped, scope: 0), "127.0.0.1")
        let mappedAny = [UInt8](repeating: 0, count: 10) + [0xff, 0xff, 0, 0, 0, 0]
        XCTAssertEqual(AddressFormatter.format(ipv6Bytes: mappedAny, scope: 0), "*")
    }

    func testLinkLocalEmbeddedScope() {
        let loopbackIndex = if_nametoindex("lo0")
        XCTAssertNotEqual(loopbackIndex, 0)
        var bytes: [UInt8] = [0xfe, 0x80, 0, UInt8(loopbackIndex)] + [UInt8](repeating: 0, count: 11) + [1]
        XCTAssertEqual(AddressFormatter.format(ipv6Bytes: bytes, scope: 0), "fe80::1%lo0")

        bytes[3] = 0
        XCTAssertEqual(AddressFormatter.format(ipv6Bytes: bytes, scope: loopbackIndex), "fe80::1%lo0")
    }

    func testScopeIgnoredForGlobalAddresses() {
        let bytes: [UInt8] = [0x20, 0x01, 0x0d, 0xb8] + [UInt8](repeating: 0, count: 11) + [1]
        XCTAssertEqual(AddressFormatter.format(ipv6Bytes: bytes, scope: 4), "2001:db8::1")
    }

    func testMalformedInput() {
        XCTAssertEqual(AddressFormatter.format(ipv4Bytes: [1, 2, 3]), "?")
        XCTAssertEqual(AddressFormatter.format(ipv6Bytes: [1, 2, 3], scope: 0), "?")
    }

    func testSortingWildcardThenIPv4NumericThenIPv6() {
        let sorted = AddressFormatter.sorted(["::1", "10.0.0.2", "*", "9.0.0.1", "127.0.0.1", "fe80::1%lo0"])
        XCTAssertEqual(sorted, ["*", "9.0.0.1", "10.0.0.2", "127.0.0.1", "::1", "fe80::1%lo0"])
    }
}
