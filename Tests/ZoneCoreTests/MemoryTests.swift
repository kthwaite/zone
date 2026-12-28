import Testing
@testable import ZoneCore

struct MemoryTests {
    let reading = MemoryReading(
        total: 1000, app: 300, wired: 100, compressed: 200, cached: 250, swapUsed: 0, pressure: .normal
    )

    @Test func usedMemoryExcludesCachedFiles() {
        #expect(reading.used == 600)
        #expect(reading.usedFraction == 0.6)
    }

    @Test(arguments: [(1, MemoryPressure.normal), (2, .warning), (4, .critical), (99, .normal)])
    func pressureFollowsTheKernelLevel(level: Int, expected: MemoryPressure) {
        #expect(MemoryPressure(kernelLevel: level) == expected)
    }
}
