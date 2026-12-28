import Darwin

public enum MemoryPressure: Sendable {
    case normal, warning, critical

    init(kernelLevel: Int) {
        switch kernelLevel {
        case 2: self = .warning
        case 4: self = .critical
        default: self = .normal
        }
    }
}

/// Amounts in bytes, split the way Activity Monitor splits them.
public struct MemoryReading: Equatable, Sendable {
    public var total, app, wired, compressed, cached, swapUsed: UInt64
    public var pressure: MemoryPressure

    public var used: UInt64 { app + wired + compressed }
    public var usedFraction: Double { total > 0 ? min(Double(used) / Double(total), 1) : 0 }
}

struct MemorySource {
    private let host = mach_host_self()
    private let total: UInt64 = systemValue("hw.memsize") ?? 0

    func read() -> MemoryReading {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(
            MemoryLayout<vm_statistics64>.stride / MemoryLayout<integer_t>.stride
        )
        _ = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(host, HOST_VM_INFO64, $0, &count)
            }
        }
        let page = UInt64(getpagesize())
        let purgeable = UInt64(stats.purgeable_count)
        let anonymous = UInt64(stats.internal_page_count)
        let swap: xsw_usage? = systemValue("vm.swapusage")
        let level: Int32 = systemValue("kern.memorystatus_vm_pressure_level") ?? 1
        return MemoryReading(
            total: total,
            app: (anonymous > purgeable ? anonymous - purgeable : 0) * page,
            wired: UInt64(stats.wire_count) * page,
            compressed: UInt64(stats.compressor_page_count) * page,
            cached: (UInt64(stats.external_page_count) + purgeable) * page,
            swapUsed: swap?.xsu_used ?? 0,
            pressure: MemoryPressure(kernelLevel: Int(level))
        )
    }
}

/// Reads a fixed-size value from `sysctl`. `T` must match the type the kernel uses for `name`.
func systemValue<T: BitwiseCopyable>(_ name: String) -> T? {
    var size = MemoryLayout<T>.size
    return withUnsafeTemporaryAllocation(of: T.self, capacity: 1) { buffer in
        guard sysctlbyname(name, buffer.baseAddress, &size, nil, 0) == 0, size == MemoryLayout<T>.size
        else { return nil }
        return buffer[0]
    }
}
