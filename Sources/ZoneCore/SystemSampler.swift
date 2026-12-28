import Darwin
import Foundation

public struct SystemReading: Equatable, Sendable {
    public var cpu: CPUReading
    public var gpu: GPUReading?
    public var memory: MemoryReading
    public var network: NetworkRate
}

/// Reads whole-machine usage. CPU and network figures cover the time since the previous read.
public actor SystemSampler {
    private var cpu = CPUSource()
    private let memory = MemorySource()
    private var network = NetworkTotals.read()
    private var networkTime = awakeNanoseconds()

    public init() {}

    public func read() -> SystemReading {
        let totals = NetworkTotals.read()
        let time = awakeNanoseconds()
        let rate = totals.rate(since: network, seconds: Double(time - networkTime) / 1e9)
        network = totals
        networkTime = time
        return SystemReading(cpu: cpu.read(), gpu: readGPU(), memory: memory.read(), network: rate)
    }
}

/// A clock that stops while the Mac sleeps, so a sleep does not dilute rates.
func awakeNanoseconds() -> UInt64 {
    DispatchTime.now().uptimeNanoseconds
}

/// Seconds since the Mac started, including time asleep.
public func systemUptime() -> TimeInterval {
    guard let boot: timeval = systemValue("kern.boottime") else { return 0 }
    return Date().timeIntervalSince1970 - Double(boot.tv_sec) - Double(boot.tv_usec) / 1e6
}
