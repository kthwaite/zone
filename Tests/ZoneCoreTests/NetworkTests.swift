import Testing
@testable import ZoneCore

struct NetworkTests {
    @Test func rateIsBytesMovedPerSecond() {
        let rate = NetworkTotals(received: 5000, sent: 300)
            .rate(since: NetworkTotals(received: 1000, sent: 100), seconds: 2)
        #expect(rate == NetworkRate(received: 2000, sent: 100))
    }

    @Test func aCounterResetReadsAsZeroNotAsASpike() {
        let rate = NetworkTotals(received: 10, sent: 500)
            .rate(since: NetworkTotals(received: 4_000_000_000, sent: 100), seconds: 2)
        #expect(rate == NetworkRate(received: 0, sent: 200))
    }

    @Test func noElapsedTimeReadsAsZero() {
        let rate = NetworkTotals(received: 10, sent: 10).rate(since: .init(received: 0, sent: 0), seconds: 0)
        #expect(rate == NetworkRate(received: 0, sent: 0))
    }

    @Test(arguments: [("en0", true), ("en12", true), ("pdp_ip0", true),
                      ("lo0", false), ("utun4", false), ("bridge0", false), ("awdl0", false), ("enc0", false)])
    func onlyPhysicalInterfacesCount(name: String, counts: Bool) {
        #expect(NetworkTotals.countsInterface(named: name) == counts)
    }
}
