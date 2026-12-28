import Darwin

/// Bytes per second.
public struct NetworkRate: Equatable, Sendable {
    public var received, sent: Double
}

/// Bytes moved since each interface came up.
struct NetworkTotals: Equatable {
    var received, sent: UInt64

    /// A counter that went down was reset, so it reads as zero for one sample.
    func rate(since earlier: NetworkTotals, seconds: Double) -> NetworkRate {
        guard seconds > 0 else { return NetworkRate(received: 0, sent: 0) }
        func rate(_ now: UInt64, _ then: UInt64) -> Double { now >= then ? Double(now - then) / seconds : 0 }
        return NetworkRate(received: rate(received, earlier.received), sent: rate(sent, earlier.sent))
    }

    /// Only hardware counts: Ethernet, Wi-Fi and cellular. VPN traffic also crosses one of these,
    /// so adding virtual interfaces would count it twice.
    static func countsInterface(named name: String) -> Bool {
        name.wholeMatch(of: /(en|pdp_ip)\d+/) != nil
    }

    static func read() -> NetworkTotals {
        var totals = NetworkTotals(received: 0, sent: 0)
        var query: [Int32] = [CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0]
        var size = 0
        guard sysctl(&query, 6, nil, &size, nil, 0) == 0 else { return totals }
        size += 4096 // An interface may appear between the two calls.
        var buffer = [UInt8](repeating: 0, count: size)
        guard sysctl(&query, 6, &buffer, &size, nil, 0) == 0 else { return totals }

        buffer.withUnsafeBytes { bytes in
            var offset = 0
            while offset + MemoryLayout<if_msghdr>.size <= size {
                let header = bytes.loadUnaligned(fromByteOffset: offset, as: if_msghdr.self)
                guard header.ifm_msglen > 0 else { break }
                if Int32(header.ifm_type) == RTM_IFINFO2, offset + MemoryLayout<if_msghdr2>.size <= size {
                    let info = bytes.loadUnaligned(fromByteOffset: offset, as: if_msghdr2.self)
                    // Most interfaces are unused. Skipping them avoids looking up their names.
                    if info.ifm_data.ifi_ibytes + info.ifm_data.ifi_obytes > 0,
                       let name = interfaceName(info.ifm_index), countsInterface(named: name) {
                        totals.received += info.ifm_data.ifi_ibytes
                        totals.sent += info.ifm_data.ifi_obytes
                    }
                }
                offset += Int(header.ifm_msglen)
            }
        }
        return totals
    }

    private static func interfaceName(_ index: UInt16) -> String? {
        withUnsafeTemporaryAllocation(of: CChar.self, capacity: Int(IFNAMSIZ)) { buffer in
            if_indextoname(UInt32(index), buffer.baseAddress).map { String(cString: $0) }
        }
    }
}
