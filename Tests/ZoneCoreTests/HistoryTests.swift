import Foundation
import Testing
@testable import ZoneCore

struct HistoryTests {
    let start = Date(timeIntervalSinceReferenceDate: 1_000_000)

    func sample(at seconds: Double, cpu: Double = 0) -> Sample {
        Sample(date: start + seconds, gpu: 0, cpu: cpu, ram: 0, received: 0, sent: 0)
    }

    func history(_ samples: [Sample]) -> History {
        var history = History()
        for sample in samples { history.append(sample) }
        return history
    }

    @Test func shortRangeKeepsEverySample() {
        let trace = history((0..<150).map { sample(at: Double($0) * 2, cpu: 0.5) }).trace(over: .fiveMinutes)
        #expect(trace.points.count == 150)
    }

    @Test func rangeEndsAtTheLatestSampleAndDropsOlderOnes() {
        let trace = history((0...300).map { sample(at: Double($0) * 2) }).trace(over: .fiveMinutes)
        #expect(trace.domain.upperBound == start + 600)
        #expect(trace.domain.lowerBound == start + 300)
        #expect(trace.points.allSatisfy { trace.domain.contains($0.sample.date) })
    }

    @Test func longRangeAveragesIntoAFewHundredPointsAtMost() {
        let samples = (0..<1800).map { sample(at: Double($0) * 2, cpu: $0.isMultiple(of: 2) ? 0.2 : 0.4) }
        let trace = history(samples).trace(over: .oneHour)
        #expect(trace.points.count <= 200)
        #expect(trace.points.count >= 100)
        #expect(trace.points.allSatisfy { abs($0.sample.cpu - 0.3) < 0.02 })
    }

    @Test func pastAveragesDoNotShiftWhenNewSamplesArrive() {
        var history = history((0..<900).map { sample(at: Double($0) * 2, cpu: Double($0 % 7) / 7) })
        let before = history.trace(over: .oneHour).points
        history.append(sample(at: 1800, cpu: 1))
        let after = history.trace(over: .oneHour).points
        #expect(before.dropLast(2).map(\.sample) == after.prefix(before.count - 2).map(\.sample))
    }

    @Test func aGapStartsANewSegment() {
        let samples = [0, 2, 4, 100, 102].map { sample(at: $0) }
        #expect(history(samples).trace(over: .fiveMinutes).points.map(\.segment) == [0, 0, 0, 1, 1])
    }

    @Test func nearestFindsTheClosestPoint() {
        let trace = history([0, 2, 4].map { sample(at: $0, cpu: $0 / 10) }).trace(over: .fiveMinutes)
        #expect(trace.nearest(to: start + 2.4)?.cpu == 0.2)
        #expect(trace.nearest(to: start + 999)?.cpu == 0.4)
        #expect(Trace.empty.nearest(to: start) == nil)
    }

    @Test func nearestIgnoresTimesInsideAGap() {
        let trace = history([0, 2, 200, 202].map { sample(at: $0) }).trace(over: .fiveMinutes)
        #expect(trace.nearest(to: start + 100) == nil)
    }

    @Test func nearestIgnoresTimesBeforeTheFirstSample() {
        let trace = history([100, 102].map { sample(at: $0) }).trace(over: .fiveMinutes)
        #expect(trace.nearest(to: start) == nil)
    }

    @Test func samplesOlderThanADayAreDiscarded() {
        var history = History()
        for hour in 0..<60 { history.append(sample(at: Double(hour) * 3600)) }
        #expect(history.samples.count <= 28)
        #expect(history.samples.last?.date == start + 59 * 3600)
    }

    @Test func aClockMovedBackwardsStartsAfresh() {
        let history = history([sample(at: 100), sample(at: 102), sample(at: 10)])
        #expect(history.samples.map(\.date) == [start + 10])
    }
}
