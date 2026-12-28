import Foundation
import Testing
@testable import ZoneCore

private let thisProgram = Program(executable: executablePath(of: getpid())!, responsible: nil)

/// These read the Mac the tests run on, so they check bounds and relationships, not fixed values.
@Suite(.serialized) struct LiveTests {
    @Test func systemReadingIsPlausible() async throws {
        let sampler = SystemSampler()
        try await Task.sleep(for: .milliseconds(300))
        let reading = await sampler.read()

        #expect((0...1).contains(reading.cpu.load.total))
        #expect(reading.cpu.cores.count == ProcessInfo.processInfo.processorCount)
        #expect(reading.memory.total == ProcessInfo.processInfo.physicalMemory)
        #expect(reading.memory.usedFraction > 0.02 && reading.memory.usedFraction < 1)
        #expect((0...1).contains(try #require(reading.gpu).utilization))
        #expect(reading.network.received >= 0)
    }

    @Test func aBusyThreadShowsUpAsThisProgram() async throws {
        let sampler = ProgramSampler()
        _ = await sampler.top(.cpu, limit: 500)
        let spinner = Thread { while !Thread.current.isCancelled {} }
        spinner.start()
        try await Task.sleep(for: .seconds(1))
        let usage = try #require(await sampler.top(.cpu, limit: 500))
        spinner.cancel()

        let own = try #require(usage.first { $0.program == thisProgram })
        let oneCore = 1 / Double(ProcessInfo.processInfo.processorCount)
        #expect(own.value > oneCore * 0.5)
        #expect(own.value < oneCore * 2)
    }

    @Test func cpuNeedsTwoLooksBeforeItCanReport() async {
        #expect(await ProgramSampler().top(.cpu, limit: 5) == nil)
    }

    @Test func memoryIncludesProgramsOwnedByTheSystem() async throws {
        let usage = try #require(await ProgramSampler().top(.ram, limit: 2000))
        #expect(usage.contains { $0.program.name == "WindowServer" })
        #expect(usage.contains { $0.program.name == "kernel_task" })
        #expect(usage.contains { $0.program == thisProgram })
    }

    @Test func aChildProcessShowsItsScriptFolderAndParent() async throws {
        let folder = FileManager.default.temporaryDirectory.resolvingSymlinksInPath()
        let script = folder.appending(path: "zone-test-server.sh")
        try "while :; do :; done".write(to: script, atomically: true, encoding: .utf8)
        let child = Process()
        child.executableURL = URL(filePath: "/bin/bash")
        child.arguments = [script.path, "--stdio", "--api-key", "hidden"]
        child.currentDirectoryURL = folder
        try child.run()
        defer { child.terminate() }
        try await Task.sleep(for: .milliseconds(200))

        let usage = try #require(await ProgramSampler().top(.ram, limit: 2000))
        let process = try #require(usage.flatMap(\.processes).first { $0.id == child.processIdentifier })
        #expect(process.detail.title == "zone-test-server")
        #expect(process.detail.origin.last == thisProgram.name)
        #expect(process.detail.directory.map { URL(filePath: $0).lastPathComponent } == folder.lastPathComponent)
        #expect(process.detail.command?.hasSuffix("zone-test-server.sh --stdio --api-key ••••") == true)
    }

    @Test func startupDiskIsListedFirst() async throws {
        let disk = try #require(await DiskSampler().read().first)
        #expect(disk.id == "/")
        #expect(disk.total > 0)
        #expect(disk.free > 0 && disk.free < disk.total)
    }

    @Test func uptimeMatchesTheBootTime() {
        #expect(systemUptime() >= ProcessInfo.processInfo.systemUptime - 5)
    }
}
