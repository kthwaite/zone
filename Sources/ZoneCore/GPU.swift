import Darwin
import Foundation
import IOKit

public struct GPUReading: Equatable, Sendable {
    /// Shares of time from 0 to 1.
    public var utilization, renderer, tiler: Double
    public var memoryInUse: UInt64
}

/// Reads the busiest GPU. Macs with Apple silicon have one.
func readGPU() -> GPUReading? {
    registryServices(ofClass: "IOAccelerator") { entry -> GPUReading? in
        guard let stats = registryProperty(entry, "PerformanceStatistics") as? [String: Any] else { return nil }
        func share(_ key: String) -> Double? {
            (stats[key] as? NSNumber).map { min(max($0.doubleValue / 100, 0), 1) }
        }
        guard let utilization = share("Device Utilization %") ?? share("GPU Activity(%)") else { return nil }
        return GPUReading(
            utilization: utilization,
            renderer: share("Renderer Utilization %") ?? 0,
            tiler: share("Tiler Utilization %") ?? 0,
            memoryInUse: (stats["In use system memory"] as? NSNumber)?.uint64Value ?? 0
        )
    }
    .max { $0.utilization < $1.utilization }
}

struct GPUClient {
    let id: UInt64
    let process: pid_t
    let nanoseconds: UInt64
}

/// Every open connection to the GPU and the GPU time it has used since it was opened.
func readGPUClients() -> [GPUClient] {
    registryServices(ofClass: "IOAccelerator") { accelerator in
        registryChildren(of: accelerator, plane: kIOServicePlane) { entry -> GPUClient? in
            var id: UInt64 = 0
            guard let usage = registryProperty(entry, "AppUsage") as? [[String: Any]], !usage.isEmpty,
                  let creator = registryProperty(entry, "IOUserClientCreator") as? String,
                  let process = parseGPUClient(creator),
                  IORegistryEntryGetRegistryEntryID(entry, &id) == KERN_SUCCESS
            else { return nil }
            let time = usage.reduce(UInt64(0)) {
                $0 + (($1["accumulatedGPUTime"] as? NSNumber)?.uint64Value ?? 0)
            }
            return GPUClient(id: id, process: process, nanoseconds: time)
        }
    }
    .flatMap { $0 }
}

/// Reads the process ID from text such as "pid 631, WindowServer".
func parseGPUClient(_ creator: String) -> pid_t? {
    guard let match = creator.prefixMatch(of: /pid (\d+)/) else { return nil }
    return pid_t(match.1)
}
