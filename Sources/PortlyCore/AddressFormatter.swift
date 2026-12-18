import Darwin

enum AddressFormatter {
    static let wildcard = "*"

    /// The address unions in `in_sockinfo` are anonymous and cannot be named in Swift, so the socket is passed
    /// whole; `insi_vflag` and the scope apply to both ends.
    static func format(_ socket: in_sockinfo, foreign: Bool) -> String {
        if socket.insi_vflag & UInt8(INI_IPV4) != 0 {
            return format(ipv4: foreign ? socket.insi_faddr.ina_46.i46a_addr4 : socket.insi_laddr.ina_46.i46a_addr4)
        }
        let scope = UInt32(truncatingIfNeeded: socket.insi_v6.in6_ifindex)
        return format(ipv6: foreign ? socket.insi_faddr.ina_6 : socket.insi_laddr.ina_6, scope: scope)
    }

    static func format(ipv4 address: in_addr) -> String {
        format(ipv4Bytes: withUnsafeBytes(of: address) { Array($0) })
    }

    static func format(ipv4Bytes bytes: [UInt8]) -> String {
        guard bytes.count == 4 else { return "?" }
        if bytes == [0, 0, 0, 0] { return wildcard }
        return bytes.map(String.init).joined(separator: ".")
    }

    static func format(ipv6 address: in6_addr, scope: UInt32) -> String {
        format(ipv6Bytes: withUnsafeBytes(of: address) { Array($0) }, scope: scope)
    }

    static func format(ipv6Bytes original: [UInt8], scope: UInt32) -> String {
        guard original.count == 16 else { return "?" }
        var bytes = original
        if bytes.allSatisfy({ $0 == 0 }) { return wildcard }
        if bytes[0..<10].allSatisfy({ $0 == 0 }) && bytes[10] == 0xff && bytes[11] == 0xff {
            return format(ipv4Bytes: Array(bytes[12..<16]))
        }

        var scope = scope
        if bytes[0] == 0xfe && bytes[1] & 0xc0 == 0x80 {
            // The kernel embeds the interface index of link-local addresses in bytes 2-3 (KAME convention).
            let embedded = UInt32(bytes[2]) << 8 | UInt32(bytes[3])
            if embedded != 0 {
                scope = embedded
                bytes[2] = 0
                bytes[3] = 0
            }
        } else {
            scope = 0
        }

        var text = [CChar](repeating: 0, count: Int(INET6_ADDRSTRLEN))
        let ok = bytes.withUnsafeBytes { raw in
            inet_ntop(AF_INET6, raw.baseAddress, &text, socklen_t(text.count)) != nil
        }
        guard ok else { return "?" }
        var result = String(cString: text)
        if scope != 0 {
            var name = [CChar](repeating: 0, count: Int(IF_NAMESIZE))
            if if_indextoname(scope, &name) != nil {
                result += "%" + String(cString: name)
            } else {
                result += "%\(scope)"
            }
        }
        return result
    }

    /// Wildcard first, then IPv4 in numeric order, then IPv6.
    static func sorted(_ addresses: Set<String>) -> [String] {
        addresses.sorted { sortKey($0) < sortKey($1) }
    }

    private static func sortKey(_ address: String) -> (Int, UInt32, String) {
        if address == wildcard { return (0, 0, address) }
        var v4 = in_addr()
        if inet_pton(AF_INET, address, &v4) == 1 { return (1, UInt32(bigEndian: v4.s_addr), address) }
        return (2, 0, address)
    }
}
