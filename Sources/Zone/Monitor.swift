import Foundation
import Observation
import ZoneCore

/// Everything the interface shows, refreshed every two seconds.
@Observable
final class Monitor {
    private(set) var reading: SystemReading?
    private(set) var trace = Trace.empty
    private(set) var disks: [Disk] = []
    /// The programs using the most of `tab`, or `nil` until they have been measured.
    private(set) var programs: [ProgramUsage]?

    /// The resource broken down in the popover, or `nil` for the overview.
    var tab = UserDefaults.standard.string(forKey: "tab").flatMap(Metric.init) {
        didSet {
            guard tab != oldValue else { return }
            UserDefaults.standard.set(tab?.rawValue, forKey: "tab")
            openProgram = nil
            watchPrograms()
        }
    }

    /// The program whose processes are showing. One at a time, so the list stays easy to scan.
    private(set) var openProgram: Program.ID?

    var range = UserDefaults.standard.string(forKey: "range").flatMap(TimeRange.init) ?? .fiveMinutes {
        didSet {
            UserDefaults.standard.set(range.rawValue, forKey: "range")
            trace = history.trace(over: range)
        }
    }

    /// Whether the popover is open. Programs, disks and chart data are only gathered while it is.
    var isVisible = false {
        didSet {
            guard isVisible != oldValue else { return }
            if isVisible { trace = history.trace(over: range) }
            watchPrograms()
            watchDisks()
        }
    }

    private static let programLimit = 12
    private static let interval = Duration.seconds(2)

    @ObservationIgnored private var history = History()
    @ObservationIgnored private let systemSampler = SystemSampler()
    @ObservationIgnored private let programSampler = ProgramSampler()
    @ObservationIgnored private let diskSampler = DiskSampler()
    @ObservationIgnored private var programTask: Task<Void, Never>?
    @ObservationIgnored private var diskTask: Task<Void, Never>?

    func start() {
        Task {
            // The first reading covers the time since the sampler was created, so give it some.
            try? await Task.sleep(for: .milliseconds(500))
            while true {
                record(await systemSampler.read())
                try? await Task.sleep(for: Self.interval, tolerance: .milliseconds(200))
            }
        }
    }

    func toggle(_ usage: ProgramUsage) {
        openProgram = openProgram == usage.id ? nil : usage.id
    }

    private func record(_ reading: SystemReading) {
        self.reading = reading
        history.append(Sample(
            date: .now,
            gpu: reading.gpu?.utilization ?? 0,
            cpu: reading.cpu.load.total,
            ram: reading.memory.usedFraction,
            received: reading.network.received,
            sent: reading.network.sent
        ))
        if isVisible { trace = history.trace(over: range) }
    }

    private func watchPrograms() {
        programTask?.cancel()
        programs = nil
        guard isVisible, let tab else { return }
        programTask = Task {
            await programSampler.reset()
            while !Task.isCancelled {
                let pin = openProgram.flatMap { open in
                    programs?.firstIndex { $0.id == open }.map { ProgramUsage.Pin(program: open, index: $0) }
                }
                let usage = await programSampler.top(tab, limit: Self.programLimit, pin: pin)
                guard !Task.isCancelled else { return }
                programs = usage
                // GPU and CPU use is measured between two looks, so take the second one soon.
                try? await Task.sleep(for: usage == nil ? .milliseconds(700) : Self.interval)
            }
        }
    }

    private func watchDisks() {
        diskTask?.cancel()
        guard isVisible else { return }
        diskTask = Task {
            while !Task.isCancelled {
                disks = await diskSampler.read()
                try? await Task.sleep(for: .seconds(10))
            }
        }
    }
}
