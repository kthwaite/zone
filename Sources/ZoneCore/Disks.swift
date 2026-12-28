import Foundation

public struct Disk: Equatable, Sendable, Identifiable {
    /// Where the volume is mounted.
    public let id: String
    public let name: String
    /// Bytes.
    public let total, free: Int64

    public var usedFraction: Double { total > 0 ? Double(total - free) / Double(total) : 0 }
}

/// Runs on its own queue because a disk that is waking up can take seconds to answer.
public actor DiskSampler {
    private let queue = DispatchSerialQueue(label: "zone.disks", qos: .utility)
    public nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

    public init() {}

    /// The startup disk, then other attached volumes by name. Network volumes are left out.
    public func read() -> [Disk] {
        let volumes = FileManager.default.mountedVolumeURLs(
            includingResourceValuesForKeys: [.volumeIsLocalKey], options: .skipHiddenVolumes
        ) ?? []
        return volumes.compactMap(disk).sorted {
            ($0.id == "/" ? 0 : 1, $0.name, $0.id) < ($1.id == "/" ? 0 : 1, $1.name, $1.id)
        }
    }

    private func disk(at url: URL) -> Disk? {
        guard (try? url.resourceValues(forKeys: [.volumeIsLocalKey]))?.volumeIsLocal == true,
              let values = try? url.resourceValues(forKeys: [
                  .volumeNameKey, .volumeTotalCapacityKey,
                  .volumeAvailableCapacityKey, .volumeAvailableCapacityForImportantUsageKey,
              ]),
              let total = values.volumeTotalCapacity, total > 0
        else { return nil }
        // Finder's figure, which counts space macOS can clear on demand. Some formats report 0 for it.
        let clearable = values.volumeAvailableCapacityForImportantUsage ?? 0
        let free = max(clearable, Int64(values.volumeAvailableCapacity ?? 0))
        return Disk(id: url.path, name: values.volumeName ?? url.lastPathComponent, total: Int64(total), free: free)
    }
}
