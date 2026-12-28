import Foundation
import Testing
@testable import ZoneCore

struct FormatTests {
    @Test(arguments: [(0.0, "0%"), (0.004, "0%"), (0.126, "13%"), (1.0, "100%"), (1.3, "100%")])
    func wholePercent(value: Double, expected: String) {
        #expect(Format.percent(value) == expected)
    }

    @Test(arguments: [(0.0004, "<0.1%"), (0.0312, "3.1%"), (0.25, "25.0%")])
    func finePercentForProgramRows(value: Double, expected: String) {
        #expect(Format.finePercent(value) == expected)
    }

    @Test(arguments: [(0.0, "0 KB/s"), (900.0, "1 KB/s"), (45_300.0, "45 KB/s"), (1_250_000.0, "1.3 MB/s"),
                      (125_000_000.0, "125 MB/s"), (2_500_000_000.0, "2.5 GB/s"), (999_900.0, "1 MB/s")])
    func networkRate(value: Double, expected: String) {
        #expect(Format.rate(value) == expected)
    }

    @Test(arguments: [(UInt64(0), "0 MB"), (UInt64(512) << 20, "512 MB"), (UInt64(1735) << 20, "1.7 GB"),
                      (UInt64(64) << 30, "64 GB")])
    func memoryUsesBinaryUnits(value: UInt64, expected: String) {
        #expect(Format.memory(value) == expected)
    }

    @Test(arguments: [(UInt64(512) << 20, "512 MB"), (UInt64(5) << 30, "5.0 GB"), (UInt64(14) << 30, "14.0 GB")])
    func fineMemoryKeepsOneDecimalSoColumnsLineUp(value: UInt64, expected: String) {
        #expect(Format.fineMemory(value) == expected)
    }

    @Test(arguments: [(Int64(108_724_107_859), "109 GB"), (Int64(1_995_218_165_760), "2 TB"),
                      (Int64(460_000_000), "460 MB")])
    func diskUsesDecimalUnitsLikeFinder(value: Int64, expected: String) {
        #expect(Format.disk(value) == expected)
    }

    @Test(arguments: [(30.0, "less than a minute"), (60.0, "1 minute"), (7500.0, "2 hours, 5 minutes"),
                      (3600.0, "1 hour"), (471_720.0, "5 days, 11 hours"), (86400.0, "1 day")])
    func uptimeShowsTheTwoLargestUnits(seconds: Double, expected: String) {
        #expect(Format.uptime(seconds) == expected)
    }

    @Test(arguments: [(0.0, 100_000.0), (90_000, 100_000), (130_000, 200_000), (2_100_000, 5_000_000),
                      (5_000_000, 5_000_000), (61_000_000, 100_000_000)])
    func networkAxisEndsOnARoundNumber(peak: Double, expected: Double) {
        #expect(Format.axisLimit(forRate: peak) == expected)
    }
}
