import Foundation
import Testing
@testable import DroidBatCore

private func r(_ level: Int, charging: Bool = false, temp: Double? = 30) -> BatteryReading {
    BatteryReading(level: level, charging: charging, tempC: temp)
}

@Suite struct AlertPolicyTests {
    @Test func lowFiresOnceThenRearms() {
        var p = AlertPolicy()
        #expect(p.observe(r(25)) == [])
        #expect(p.observe(r(20)) == [.low(20)])
        #expect(p.observe(r(18)) == [])
        #expect(p.observe(r(24)) == [])          // not past margin yet
        #expect(p.observe(r(20)) == [])
        #expect(p.observe(r(25)) == [])          // re-armed here
        #expect(p.observe(r(19)) == [.low(19)])
    }

    @Test func criticalSupersedesLow() {
        var p = AlertPolicy()
        #expect(p.observe(r(30)) == [])
        #expect(p.observe(r(9)) == [.critical(9)])
        #expect(p.observe(r(8)) == [])
    }

    @Test func lowThenCritical() {
        var p = AlertPolicy()
        #expect(p.observe(r(20)) == [.low(20)])
        #expect(p.observe(r(10)) == [.critical(10)])
    }

    @Test func noLowAlertWhileCharging() {
        var p = AlertPolicy()
        #expect(p.observe(r(5, charging: true)) == [])
    }

    @Test func fullFiresOnceAndRearmsOnUnplug() {
        var p = AlertPolicy()
        #expect(p.observe(r(99, charging: true)) == [])
        #expect(p.observe(r(100, charging: true)) == [.full])
        #expect(p.observe(r(100, charging: true)) == [])
        #expect(p.observe(r(100, charging: false)) == [])
        #expect(p.observe(r(100, charging: true)) == [.full])
    }

    @Test func hotWithHysteresis() {
        var p = AlertPolicy()
        #expect(p.observe(r(50, temp: 45.2)) == [.hot(45.2)])
        #expect(p.observe(r(50, temp: 43)) == [])
        #expect(p.observe(r(50, temp: 46)) == [])
        #expect(p.observe(r(50, temp: 42)) == [])   // re-armed
        #expect(p.observe(r(50, temp: 45)) == [.hot(45)])
    }

    @Test func unreachableAfterFifteenMinutesThenReachable() {
        var p = AlertPolicy()
        let t0 = Date(timeIntervalSince1970: 0)
        for m in stride(from: 0, through: 14, by: 2) {          // failing poll every 2 min
            #expect(p.observeFailure(at: t0 + Double(m) * 60) == [])
        }
        #expect(p.observeFailure(at: t0 + 16 * 60) == [.unreachable(minutes: 16)])
        #expect(p.observeFailure(at: t0 + 18 * 60) == [])
        #expect(p.observe(r(80), at: t0 + 19 * 60) == [.reachable])
        #expect(p.observeFailure(at: t0 + 20 * 60) == [])   // clock restarted
    }

    @Test func macSleepGapIsNotCountedAsOutage() {
        var p = AlertPolicy()
        let t0 = Date(timeIntervalSince1970: 0)
        _ = p.observeFailure(at: t0)
        // Mac slept two hours; first failure after wake must not claim 120 min.
        #expect(p.observeFailure(at: t0 + 120 * 60) == [])
        #expect(p.observeFailure(at: t0 + 122 * 60) == [])
    }

    @Test func shortOutageIsSilent() {
        var p = AlertPolicy()
        let t0 = Date(timeIntervalSince1970: 0)
        _ = p.observeFailure(at: t0)
        #expect(p.observe(r(80), at: t0 + 60) == [])
    }

    @Test func pollInterval() {
        let p = AlertPolicy()
        #expect(p.nextPollInterval(after: r(80)) == 300)
        #expect(p.nextPollInterval(after: r(20)) == 60)
        #expect(p.nextPollInterval(after: r(96, charging: true)) == 60)
        #expect(p.nextPollInterval(after: r(50, charging: true)) == 300)
        #expect(p.nextPollInterval(after: r(50, temp: 43)) == 60)
        #expect(p.nextPollInterval(after: nil) == 120)
    }
}
