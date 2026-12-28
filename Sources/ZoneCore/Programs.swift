import Darwin
import Foundation

public enum Metric: String, CaseIterable, Identifiable, Sendable {
    case gpu, cpu, ram

    public var id: Self { self }
}

/// What a person would call the program behind a process: an app, or a command by name.
public struct Program: Sendable, Identifiable, Hashable {
    public let id: String
    public let name: String
    /// The app bundle or executable, for finding an icon.
    public let path: String

    public var isApp: Bool { path.hasSuffix(".app") }

    /// Whether it is one of the background programs that come with macOS.
    public var isPartOfMacOS: Bool {
        !isApp && (path == "kernel_task" || path.hasPrefix("/System/") || path.hasPrefix("/sbin/")
            || path.hasPrefix("/usr/") && !path.hasPrefix("/usr/local/"))
    }

    /// - Parameter responsible: The executable of the process macOS holds responsible for this one.
    init(executable: String, responsible: String?) {
        // System services such as Safari's web pages live outside the app that uses them. Commands are
        // not treated this way, because everything run in a terminal would be listed as the terminal.
        let isService = executable.contains(".xpc/")
        if let app = Self.outermostApp(in: executable) ?? (isService ? responsible.flatMap(Self.outermostApp) : nil) {
            id = app
            name = String((app as NSString).lastPathComponent.dropLast(".app".count))
            path = app
        } else {
            name = (executable as NSString).lastPathComponent
            id = name
            path = executable
        }
    }

    private static func outermostApp(in path: String) -> String? {
        path.range(of: ".app/").map { String(path[..<path.index(before: $0.upperBound)]) }
    }

    public static func == (a: Program, b: Program) -> Bool { a.id == b.id }
    public func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

/// One process of a program, and its part of the program's use.
public struct ProcessUsage: Sendable, Identifiable {
    public let id: pid_t
    /// In the same unit as the program's value.
    public let value: Double
    public var detail: ProcessDetail
}

public struct ProcessDetail: Equatable, Sendable {
    /// What the process is running or, for an app's helper, what it is for.
    public var title: String
    /// The programs that led to it, outermost first. Empty if macOS or its own app started it.
    public var origin: [String] = []
    /// The folder it is working in.
    public var directory: String?
    /// Its command line, with secrets hidden.
    public var command: String?
}

public struct ProgramUsage: Sendable, Identifiable {
    public let program: Program
    /// A share of the whole machine from 0 to 1 for GPU and CPU, or bytes for RAM.
    public let value: Double
    /// Largest first.
    public var processes: [ProcessUsage]

    public var id: String { program.id }

    init(program: Program, processes: [ProcessUsage]) {
        self.program = program
        self.processes = processes.sorted { ($1.value, $0.id) < ($0.value, $1.id) }
        value = processes.reduce(0) { $0 + $1.value }
    }

    /// Whether opening the row would show anything new.
    public var hasDetails: Bool {
        processes.count > 1 || processes.contains { !$0.detail.origin.isEmpty || $0.detail.command != nil }
    }

    /// A few words that tell this program apart from others of the same name.
    public var summary: String? {
        guard processes.contains(where: { !$0.detail.origin.isEmpty || $0.detail.command != nil }) else {
            return processes.count > 1 ? "\(processes.count) processes" : nil
        }
        let starter = processes[0].detail.origin.last.map { "from \($0)" }
        let titles = distinct(processes.map(\.detail.title)).filter { $0 != program.name }
        if !titles.isEmpty {
            return titles.count == 1 ? [titles[0], starter].compactMap(\.self).joined(separator: " ")
                : titles.joined(separator: ", ")
        }
        let folders = distinct(processes.compactMap(\.detail.directory).map { ($0 as NSString).lastPathComponent })
        let places = folders.isEmpty ? nil : "in " + folders.joined(separator: ", ")
        let parts = [places, folders.count < 2 ? starter : nil].compactMap(\.self)
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }

    /// Holds a program at a position in the list, so a row someone has opened does not move or vanish.
    public struct Pin: Sendable {
        let program: Program.ID
        let index: Int

        public init(program: Program.ID, index: Int) {
            self.program = program
            self.index = index
        }
    }

    static func rank(_ processes: [(pid_t, Program, Double)], limit: Int, pin: Pin? = nil) -> [ProgramUsage] {
        var groups: [Program: [ProcessUsage]] = [:]
        for (process, program, value) in processes where value > 0 || program.id == pin?.program {
            groups[program, default: []].append(
                ProcessUsage(id: process, value: value, detail: ProcessDetail(title: program.name))
            )
        }
        var ranked = groups
            .map { ProgramUsage(program: $0, processes: $1) }
            .sorted { $0.value != $1.value ? $0.value > $1.value : $0.program.name < $1.program.name }
        guard let pin, let position = ranked.firstIndex(where: { $0.id == pin.program }) else {
            return Array(ranked.prefix(limit))
        }
        let pinned = ranked.remove(at: position)
        ranked = Array(ranked.prefix(limit - 1))
        ranked.insert(pinned, at: min(pin.index, ranked.count))
        return ranked
    }
}

private func distinct(_ values: [String]) -> [String] {
    var seen = Set<String>()
    return values.filter { seen.insert($0).inserted }
}

/// How much each counter grew. A counter that is new, or lower than before, belongs to something that
/// started since the last look, so it counts in full.
func growth<Key: Hashable>(from earlier: [Key: UInt64], to now: [Key: UInt64]) -> [Key: UInt64] {
    var result: [Key: UInt64] = [:]
    for (key, value) in now {
        let before = earlier[key] ?? 0
        result[key] = value >= before ? value - before : value
    }
    return result
}

/// Finds the programs using the most of a resource. GPU and CPU figures cover the time since the previous
/// call for the same resource, so the first call returns `nil`.
public actor ProgramSampler {
    private struct Baseline<Key: Hashable> {
        var counters: [Key: UInt64]
        var time: UInt64
    }

    private let queue = DispatchSerialQueue(label: "zone.programs", qos: .userInitiated)
    public nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

    private let coreCount = Double(ProcessInfo.processInfo.processorCount)
    private var programs: [pid_t: (path: String, program: Program)] = [:]
    private var commands: [pid_t: (path: String, arguments: [String]?, command: Command)] = [:]
    private let argumentBuffer = ArgumentBuffer()
    private var cpuBaseline: Baseline<pid_t>?
    private var gpuBaseline: Baseline<UInt64>?
    private var protectedMemory: (bytes: [pid_t: UInt64], time: UInt64)?

    public init() {}

    public func top(_ metric: Metric, limit: Int, pin: ProgramUsage.Pin? = nil) -> [ProgramUsage]? {
        let processes = switch metric {
        case .gpu: gpuUse()
        case .cpu: cpuUse()
        case .ram: memoryUse()
        }
        guard let processes else { return nil }
        var ranked = ProgramUsage.rank(processes.compactMap { process, value in
            program(for: process).map { (process, $0, value) }
        }, limit: limit, pin: pin)
        // Only the programs that made the list are described, because it takes several calls per process.
        for program in ranked.indices {
            for process in ranked[program].processes.indices {
                ranked[program].processes[process].detail = detail(of: ranked[program].processes[process].id)
            }
        }
        return ranked
    }

    /// Forgets earlier readings, so the next figures do not cover the time in between.
    public func reset() {
        cpuBaseline = nil
        gpuBaseline = nil
        programs = [:]
        commands = [:]
    }

    private func gpuUse() -> [(pid_t, Double)]? {
        let clients = readGPUClients()
        let now = Baseline(
            counters: Dictionary(clients.map { ($0.id, $0.nanoseconds) }, uniquingKeysWith: +),
            time: awakeNanoseconds()
        )
        defer { gpuBaseline = now }
        guard let earlier = gpuBaseline, now.time > earlier.time else { return nil }
        let elapsed = Double(now.time - earlier.time)
        let used = growth(from: earlier.counters, to: now.counters)
        // A process can hold several connections to the GPU.
        let shares = clients.map { ($0.process, Double(used[$0.id] ?? 0) / elapsed) }
        return Dictionary(shares, uniquingKeysWith: +).map { ($0, min($1, 1)) }
    }

    private func cpuUse() -> [(pid_t, Double)]? {
        var counters: [pid_t: UInt64] = [:]
        var denied = Set<pid_t>()
        for process in processIDs() {
            if let usage = resourceUsage(of: process) {
                counters[process] = nanoseconds(fromMachTime: usage.ri_user_time + usage.ri_system_time)
            } else {
                denied.insert(process)
            }
        }
        // macOS hides other users' processes, system ones included. `ps` is allowed to see them.
        if let output = run("/bin/ps", ["-Axo", "pid=,time="]) {
            for (process, time) in parseProcessTimes(output) where denied.contains(process) {
                counters[process] = time
            }
        }
        let now = Baseline(counters: counters, time: awakeNanoseconds())
        defer { cpuBaseline = now }
        guard let earlier = cpuBaseline, now.time > earlier.time else { return nil }
        let available = Double(now.time - earlier.time) * coreCount
        return growth(from: earlier.counters, to: counters).map { ($0, Double($1) / available) }
    }

    private func memoryUse() -> [(pid_t, Double)] {
        // `top` may read system processes but takes half a second of CPU time, so it runs less often.
        let time = awakeNanoseconds()
        if protectedMemory.map({ time - $0.time > 10_000_000_000 }) ?? true,
           let output = run("/usr/bin/top", ["-l", "1", "-F", "-R", "-stats", "pid,mem"]) {
            protectedMemory = (parseProcessMemory(output), time)
        }
        return processIDs().compactMap { process in
            (resourceUsage(of: process)?.ri_phys_footprint ?? protectedMemory?.bytes[process])
                .map { (process, Double($0)) }
        }
    }

    private func program(for process: pid_t) -> Program? {
        guard let path = process == 0 ? "kernel_task" : executablePath(of: process) else { return nil }
        // The path is checked every time because a process can switch to another program, as shells do.
        if let known = programs[process], known.path == path { return known.program }
        let program = Program(executable: path, responsible: responsibleProcess(for: process).flatMap(executablePath))
        programs[process] = (path, program)
        return program
    }

    private func detail(of process: pid_t) -> ProcessDetail {
        guard let program = program(for: process), let path = executablePath(of: process) else {
            return ProcessDetail(title: "kernel_task")
        }
        let isApp = program.isApp
        var origin = lineage(of: process, parent: parentProcess) { ancestor in
            guard let other = self.program(for: ancestor), let path = executablePath(of: ancestor) else { return nil }
            if other.isApp { return isApp && other == program ? nil : other.name }
            return command(of: ancestor, path: path).shortTitle
        }
        if isApp, origin.isEmpty {
            let arguments = argumentBuffer.read(process) ?? []
            return ProcessDetail(title: helperName(executable: path, app: program.name, arguments: arguments))
        }
        if origin.isEmpty, let owner = responsibleProcess(for: process).flatMap(self.program(for:)), owner != program {
            origin = [owner.name]
        }
        let command = command(of: process, path: path)
        return ProcessDetail(
            title: command.title, origin: origin,
            directory: workingDirectory(of: process).flatMap { $0 == "/" ? nil : $0 },
            command: command.text
        )
    }

    /// Working out a command takes far longer than reading it, so that happens only when it has changed.
    private func command(of process: pid_t, path: String) -> Command {
        let arguments = argumentBuffer.read(process)
        if let known = commands[process], known.path == path, known.arguments == arguments { return known.command }
        let command = Command(executable: path, arguments: arguments)
        commands[process] = (path, arguments, command)
        return command
    }

    private func processIDs() -> [pid_t] {
        var ids = [pid_t](repeating: 0, count: Int(proc_listallpids(nil, 0)) + 64)
        let count = proc_listallpids(&ids, Int32(ids.count * MemoryLayout<pid_t>.stride))
        ids.removeLast(ids.count - max(0, min(Int(count), ids.count)))
        // A later process can be given the ID of one that has ended.
        let running = Set(ids)
        programs = programs.filter { running.contains($0.key) }
        commands = commands.filter { running.contains($0.key) }
        return ids
    }
}

// MARK: - Process information

func executablePath(of process: pid_t) -> String? {
    withUnsafeTemporaryAllocation(of: CChar.self, capacity: 4 * Int(MAXPATHLEN)) { buffer in
        proc_pidpath(process, buffer.baseAddress, UInt32(buffer.count)) > 0
            ? String(cString: buffer.baseAddress!) : nil
    }
}

private func parentProcess(of process: pid_t) -> pid_t? {
    var info = proc_bsdshortinfo()
    let size = Int32(MemoryLayout<proc_bsdshortinfo>.size)
    guard proc_pidinfo(process, PROC_PIDT_SHORTBSDINFO, 0, &info, size) == size else { return nil }
    return pid_t(info.pbsi_ppid)
}

private func workingDirectory(of process: pid_t) -> String? {
    var info = proc_vnodepathinfo()
    let size = Int32(MemoryLayout<proc_vnodepathinfo>.size)
    guard proc_pidinfo(process, PROC_PIDVNODEPATHINFO, 0, &info, size) == size else { return nil }
    let path = withUnsafeBytes(of: &info.pvi_cdir.vip_path) {
        String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self)
    }
    return path.isEmpty ? nil : path
}

/// Reads processes' arguments into one reused buffer, since macOS asks for room for the longest possible.
private final class ArgumentBuffer {
    private let bytes: UnsafeMutableRawBufferPointer

    init() {
        let longest: Int32 = systemValue("kern.argmax") ?? 1 << 20
        bytes = .allocate(byteCount: Int(longest), alignment: 16)
    }

    deinit { bytes.deallocate() }

    /// The arguments, starting with the process's own name. macOS refuses for other users' processes.
    func read(_ process: pid_t) -> [String]? {
        var query = [CTL_KERN, KERN_PROCARGS2, process]
        var size = bytes.count
        guard sysctl(&query, 3, bytes.baseAddress, &size, nil, 0) == 0 else { return nil }
        return parseCommandLine([UInt8](bytes[..<size]))
    }
}

/// The layout is a count, the executable's path, padding, then the arguments, each ended by a zero byte.
/// The process's environment follows, which is why the count matters.
func parseCommandLine(_ bytes: [UInt8]) -> [String]? {
    let header = MemoryLayout<Int32>.size
    guard bytes.count > header else { return nil }
    let count = Int(bytes.withUnsafeBytes { $0.loadUnaligned(as: Int32.self) })
    var rest = bytes[header...].drop { $0 != 0 }.drop { $0 == 0 }
    var arguments: [String] = []
    while arguments.count < count, !rest.isEmpty {
        let argument = rest.prefix { $0 != 0 }
        arguments.append(String(decoding: argument, as: UTF8.self))
        rest = rest.dropFirst(argument.count + 1)
    }
    return arguments
}

private func resourceUsage(of process: pid_t) -> rusage_info_v4? {
    var info = rusage_info_v4()
    let result = withUnsafeMutablePointer(to: &info) {
        $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
            proc_pid_rusage(process, RUSAGE_INFO_V4, $0)
        }
    }
    return result == 0 ? info : nil
}

/// The call Activity Monitor uses to group processes. It is not in Apple's public headers, so it is looked
/// up by name, and grouping falls back to file paths if it goes away.
private let responsibilityLookup: (@convention(c) (pid_t) -> pid_t)? = {
    let anyLibrary = UnsafeMutableRawPointer(bitPattern: -2)
    return dlsym(anyLibrary, "responsibility_get_pid_responsible_for_pid")
        .map { unsafeBitCast($0, to: (@convention(c) (pid_t) -> pid_t).self) }
}()

private func responsibleProcess(for process: pid_t) -> pid_t? {
    guard let owner = responsibilityLookup?(process), owner > 0, owner != process else { return nil }
    return owner
}

private let timebase: mach_timebase_info_data_t = {
    var info = mach_timebase_info_data_t()
    mach_timebase_info(&info)
    return info
}()

private func nanoseconds(fromMachTime time: UInt64) -> UInt64 {
    let (high, low) = time.multipliedFullWidth(by: UInt64(timebase.numer))
    return UInt64(timebase.denom).dividingFullWidth((high, low)).quotient
}

private func run(_ tool: String, _ arguments: [String]) -> String? {
    let process = Process()
    let pipe = Pipe()
    process.executableURL = URL(filePath: tool)
    process.arguments = arguments
    process.environment = ["LC_ALL": "C"]
    process.standardOutput = pipe
    process.standardError = FileHandle.nullDevice
    guard (try? process.run()) != nil else { return nil }
    let output = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    return process.terminationStatus == 0 ? String(decoding: output, as: UTF8.self) : nil
}

/// Reads lines such as "631 850:34.14" (process ID, then minutes and seconds) into nanoseconds.
func parseProcessTimes(_ output: String) -> [pid_t: UInt64] {
    var times: [pid_t: UInt64] = [:]
    for line in output.split(separator: "\n") {
        let fields = line.split(separator: " ")
        guard fields.count == 2, let process = pid_t(fields[0]) else { continue }
        let parts = fields[1].split(separator: ":").map { Double($0) }
        guard !parts.isEmpty, !parts.contains(nil) else { continue }
        let seconds = parts.reduce(0) { $0 * 60 + ($1 ?? 0) }
        times[process] = UInt64((seconds * 100).rounded()) * 10_000_000
    }
    return times
}

/// Reads lines such as "631 1735M" from `top` into bytes, skipping the summary above them.
func parseProcessMemory(_ output: String) -> [pid_t: UInt64] {
    var memory: [pid_t: UInt64] = [:]
    for line in output.split(separator: "\n") {
        guard let match = line.wholeMatch(of: /\s*(\d+)\s+(\d+)([BKMGT])[+-]?\s*/),
              let process = pid_t(match.1), let amount = UInt64(match.2),
              let power = "BKMGT".firstIndex(of: Character(String(match.3)))
        else { continue }
        memory[process] = amount << (10 * "BKMGT".distance(from: "BKMGT".startIndex, to: power))
    }
    return memory
}
