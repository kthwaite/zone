import Darwin
import Foundation

/// Time one core has spent in each state since boot, in kernel ticks. The kernel's counters wrap.
public struct CPUTicks: Equatable, Sendable {
    public var user, system, idle, nice: UInt32

    public static let zero = CPUTicks(user: 0, system: 0, idle: 0, nice: 0)

    public func load(since earlier: CPUTicks) -> CPULoad? {
        Self.combinedLoad(of: [self], since: [earlier])
    }

    /// The load across several cores, or `nil` if no time has passed.
    public static func combinedLoad(of cores: [CPUTicks], since earlier: [CPUTicks]) -> CPULoad? {
        var user = 0.0, system = 0.0, idle = 0.0
        for (now, then) in zip(cores, earlier) {
            user += Double(now.user &- then.user) + Double(now.nice &- then.nice)
            system += Double(now.system &- then.system)
            idle += Double(now.idle &- then.idle)
        }
        let all = user + system + idle
        return all > 0 ? CPULoad(user: user / all, system: system / all) : nil
    }
}

/// Shares of time from 0 to 1.
public struct CPULoad: Equatable, Sendable {
    public var user, system: Double
    public var total: Double { user + system }
}

public struct CPUCore: Equatable, Sendable, Identifiable {
    public let id: Int
    /// The cluster letter macOS gives the core: "E" for efficiency, "P" for performance. `nil` on Intel.
    public let cluster: String?
    public var usage: Double
}

public struct CPUReading: Equatable, Sendable {
    public var load: CPULoad
    public var cores: [CPUCore]
}

struct CPUSource {
    private let host = mach_host_self()
    private let clusters = CPUSource.readClusters()
    private var last: [CPUTicks] = []
    private var reading = CPUReading(load: CPULoad(user: 0, system: 0), cores: [])

    init() {
        last = ticks()
    }

    mutating func read() -> CPUReading {
        let now = ticks()
        guard now.count == last.count, let load = CPUTicks.combinedLoad(of: now, since: last) else {
            last = now
            return reading
        }
        let cores = now.indices.map { index in
            CPUCore(
                id: index,
                cluster: clusters.count == now.count ? clusters[index] : nil,
                usage: now[index].load(since: last[index])?.total ?? 0
            )
        }
        last = now
        reading = CPUReading(load: load, cores: cores)
        return reading
    }

    private func ticks() -> [CPUTicks] {
        var coreCount: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0
        guard host_processor_info(host, PROCESSOR_CPU_LOAD_INFO, &coreCount, &info, &infoCount) == KERN_SUCCESS,
              let info
        else { return [] }
        defer {
            let size = vm_size_t(infoCount) * vm_size_t(MemoryLayout<integer_t>.stride)
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), size)
        }
        return (0..<Int(coreCount)).map { core in
            let base = core * Int(CPU_STATE_MAX)
            func value(_ state: Int32) -> UInt32 { UInt32(bitPattern: info[base + Int(state)]) }
            return CPUTicks(
                user: value(CPU_STATE_USER), system: value(CPU_STATE_SYSTEM),
                idle: value(CPU_STATE_IDLE), nice: value(CPU_STATE_NICE)
            )
        }
    }

    private static func readClusters() -> [String] {
        registryChildren(ofPath: "IODeviceTree:/cpus", plane: "IODeviceTree") { entry in
            (registryProperty(entry, "cluster-type") as? Data)
                .map { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        }
    }
}
