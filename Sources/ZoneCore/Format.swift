import Foundation

public enum Format {
    /// A share from 0 to 1 as a whole percentage.
    public static func percent(_ share: Double) -> String {
        "\(Int((min(max(share, 0), 1) * 100).rounded()))%"
    }

    /// A share from 0 to 1 with one decimal, for small amounts.
    public static func finePercent(_ share: Double) -> String {
        let percent = share * 100
        if percent > 0, percent < 0.1 { return "<0.1%" }
        return percent.formatted(.number.precision(.fractionLength(1))) + "%"
    }

    public static func rate(_ bytesPerSecond: Double) -> String {
        amount(bytesPerSecond, step: 1000, units: ["KB/s", "MB/s", "GB/s"])
    }

    /// Memory is sold and reported in steps of 1024.
    public static func memory(_ bytes: UInt64) -> String {
        amount(Double(bytes) / 1024, step: 1024, units: ["MB", "GB", "TB"])
    }

    /// Memory with one decimal from a gigabyte up, for amounts listed in a column.
    public static func fineMemory(_ bytes: UInt64) -> String {
        amount(Double(bytes) / 1024, step: 1024, units: ["MB", "GB", "TB"], fine: true)
    }

    /// Finder reports disks in steps of 1000.
    public static func disk(_ bytes: Int64) -> String {
        amount(Double(bytes) / 1000, step: 1000, units: ["MB", "GB", "TB"])
    }

    /// The two largest units, such as "5 days, 11 hours".
    public static func uptime(_ seconds: TimeInterval) -> String {
        let minutes = Int(seconds) / 60
        let parts = [(minutes / 1440, "day"), (minutes / 60 % 24, "hour"), (minutes % 60, "minute")]
        guard let largest = parts.firstIndex(where: { $0.0 > 0 }) else { return "less than a minute" }
        return parts[largest...].prefix(2)
            .filter { $0.0 > 0 }
            .map { "\($0.0) \($0.1)\($0.0 == 1 ? "" : "s")" }
            .joined(separator: ", ")
    }

    /// The top of a chart axis that fits `peak`: 1, 2 or 5 times a power of ten, and at least 100 KB/s
    /// so that background chatter does not fill the chart.
    public static func axisLimit(forRate peak: Double) -> Double {
        let peak = max(peak, 100_000)
        let power = pow(10, log10(peak).rounded(.down))
        return [1, 2, 5, 10].map { $0 * power }.first { $0 >= peak } ?? peak
    }

    /// Divides by `step` until the number is short, starting from one step above bytes.
    private static func amount(_ value: Double, step: Double, units: [String], fine: Bool = false) -> String {
        var value = value / step
        var unit = 0
        while value.rounded() >= step, unit < units.count - 1 {
            value /= step
            unit += 1
        }
        // The smallest unit is always whole, because a fraction of it is noise.
        let showsDecimal = unit > 0 && (fine || value < 9.95)
        value = showsDecimal ? (value * 10).rounded() / 10 : value.rounded()
        let decimals = fine && showsDecimal ? 1...1 : 0...1
        return value.formatted(.number.grouping(.never).precision(.fractionLength(decimals))) + " " + units[unit]
    }
}
