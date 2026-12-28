import Foundation

public struct Sample: Equatable, Sendable {
    public var date: Date
    /// Shares from 0 to 1.
    public var gpu, cpu, ram: Double
    /// Bytes per second.
    public var received, sent: Double

    public init(date: Date, gpu: Double, cpu: Double, ram: Double, received: Double, sent: Double) {
        self.date = date
        self.gpu = gpu
        self.cpu = cpu
        self.ram = ram
        self.received = received
        self.sent = sent
    }
}

public enum TimeRange: String, CaseIterable, Identifiable, Sendable {
    case fiveMinutes, oneHour, oneDay

    public var id: Self { self }

    public var duration: TimeInterval {
        switch self {
        case .fiveMinutes: 5 * 60
        case .oneHour: 60 * 60
        case .oneDay: 24 * 60 * 60
        }
    }

    /// Seconds averaged into each plotted point, or `nil` to plot every sample.
    var bucket: TimeInterval? {
        switch self {
        case .fiveMinutes: nil
        case .oneHour: 20
        case .oneDay: 8 * 60
        }
    }
}

/// The samples to plot for one time range.
public struct Trace: Equatable, Sendable {
    public struct Point: Equatable, Sendable, Identifiable {
        public let sample: Sample
        /// Points in different segments have a gap between them, such as time asleep.
        public let segment: Int
        public var id: Date { sample.date }
    }

    public let points: [Point]
    public let domain: ClosedRange<Date>
    let gap: TimeInterval

    public static let empty = Trace(points: [], domain: .distantPast ... .distantFuture, gap: 0)

    /// The sample plotted closest to `date`, or `nil` where nothing was recorded.
    public func nearest(to date: Date) -> Sample? {
        let date = min(max(date, domain.lowerBound), domain.upperBound)
        func distance(_ point: Point) -> TimeInterval { abs(point.sample.date.timeIntervalSince(date)) }
        return points.min { distance($0) < distance($1) }.flatMap { distance($0) <= gap ? $0.sample : nil }
    }
}

/// Up to a day of samples, oldest first. Kept in memory only.
public struct History: Sendable {
    public private(set) var samples: [Sample] = []

    private static let limit = TimeRange.oneDay.duration
    /// A wait longer than this between samples counts as a gap. Samples normally come every 2 seconds.
    private static let gap: TimeInterval = 10

    public init() {}

    public mutating func append(_ sample: Sample) {
        if let last = samples.last, sample.date <= last.date { samples.removeAll() }
        samples.append(sample)
        // Trimming in batches avoids moving the whole array for every sample.
        if let first = samples.first, sample.date.timeIntervalSince(first.date) > Self.limit * 1.05 {
            samples.removeFirst(firstIndex(from: sample.date - Self.limit))
        }
    }

    public func trace(over range: TimeRange) -> Trace {
        guard let end = samples.last?.date else { return .empty }
        let domain = (end - range.duration)...end
        guard let bucket = range.bucket else {
            let visible = samples[firstIndex(from: domain.lowerBound)...]
            return Trace(points: Self.segmented(visible, gap: Self.gap), domain: domain, gap: Self.gap)
        }
        // Buckets sit at fixed times, so an averaged point stays put as new samples arrive.
        let firstBucket = (domain.lowerBound.timeIntervalSinceReferenceDate / bucket).rounded(.up)
        let visible = samples[firstIndex(from: Date(timeIntervalSinceReferenceDate: firstBucket * bucket))...]
        let averages = visible
            .chunked { ($0.date.timeIntervalSinceReferenceDate / bucket).rounded(.down) }
            .map(Self.average)
        let gap = bucket * 2
        return Trace(points: Self.segmented(averages[...], gap: gap), domain: domain, gap: gap)
    }

    private func firstIndex(from date: Date) -> Int {
        var low = 0, high = samples.count
        while low < high {
            let middle = (low + high) / 2
            if samples[middle].date < date { low = middle + 1 } else { high = middle }
        }
        return low
    }

    private static func segmented(_ samples: ArraySlice<Sample>, gap: TimeInterval) -> [Trace.Point] {
        var segment = 0
        var previous: Date?
        return samples.map { sample in
            if let previous, sample.date.timeIntervalSince(previous) > gap { segment += 1 }
            previous = sample.date
            return Trace.Point(sample: sample, segment: segment)
        }
    }

    private static func average(_ samples: ArraySlice<Sample>) -> Sample {
        let count = Double(samples.count)
        func mean(_ value: (Sample) -> Double) -> Double { samples.reduce(0) { $0 + value($1) } / count }
        return Sample(
            date: Date(timeIntervalSinceReferenceDate: mean(\.date.timeIntervalSinceReferenceDate)),
            gpu: mean(\.gpu), cpu: mean(\.cpu), ram: mean(\.ram),
            received: mean(\.received), sent: mean(\.sent)
        )
    }
}

private extension ArraySlice {
    /// Splits into runs of neighbours that share a key.
    func chunked<Key: Equatable>(by key: (Element) -> Key) -> [ArraySlice] {
        var chunks: [ArraySlice] = []
        var start = startIndex
        while start < endIndex {
            let startKey = key(self[start])
            let end = self[start...].firstIndex { key($0) != startKey } ?? endIndex
            chunks.append(self[start..<end])
            start = end
        }
        return chunks
    }
}
