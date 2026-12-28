import Testing
@testable import ZoneCore

struct CPUTests {
    @Test func loadIsTheShareOfTicksSpentBusy() throws {
        let before = CPUTicks(user: 100, system: 50, idle: 1000, nice: 0)
        let after = CPUTicks(user: 120, system: 60, idle: 1070, nice: 0)
        let load = try #require(after.load(since: before))
        #expect(abs(load.user - 0.2) < 1e-9)
        #expect(abs(load.system - 0.1) < 1e-9)
        #expect(abs(load.total - 0.3) < 1e-9)
    }

    @Test func niceTicksCountAsUserTime() throws {
        let load = try #require(CPUTicks(user: 1, system: 0, idle: 8, nice: 1).load(since: .zero))
        #expect(abs(load.user - 0.2) < 1e-9)
    }

    @Test func loadSurvivesTheKernelCounterWrappingAround() throws {
        let before = CPUTicks(user: .max - 4, system: 0, idle: 0, nice: 0)
        let after = CPUTicks(user: 5, system: 0, idle: 10, nice: 0)
        #expect(try #require(after.load(since: before)).user == 0.5)
    }

    @Test func noElapsedTicksMeansNoReading() {
        let ticks = CPUTicks(user: 1, system: 1, idle: 1, nice: 1)
        #expect(ticks.load(since: ticks) == nil)
    }

    @Test func machineLoadWeighsEveryCoreEqually() throws {
        let busy = CPUTicks(user: 100, system: 0, idle: 0, nice: 0)
        let idle = CPUTicks(user: 0, system: 0, idle: 100, nice: 0)
        let load = try #require(CPUTicks.combinedLoad(of: [busy, idle], since: [.zero, .zero]))
        #expect(load.total == 0.5)
    }
}
