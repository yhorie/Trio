import Foundation
import LoopKit
import Testing

@testable import Trio

@Suite("Trio Alerts: NoCGMReadingsMonitor") struct NoCGMReadingsMonitorTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func delays(_ spy: SpyAlertManager) -> [Int] {
        spy.issuedAlerts.compactMap { alert in
            guard case let .delayed(interval) = alert.trigger else { return nil }
            return Int((interval / 60).rounded())
        }
    }

    @Test("A fresh reading arms 15-minute steps up to 2 hours, after retracting the old ones") func freshReadingArmsLadder() {
        let spy = SpyAlertManager()
        NoCGMReadingsMonitor(trioAlertManager: spy).rearm(lastReading: now, hasCGM: true, enabled: true, now: now)
        #expect(spy.retractedIdentifiers == NoCGMReadingsMonitor.allIDs)
        #expect(delays(spy) == [15, 30, 45, 60, 75, 90, 105, 120])
        #expect(spy.issuedAlerts.map(\.identifier) == NoCGMReadingsMonitor.allIDs)
        #expect(spy.issuedAlerts.allSatisfy { $0.interruptionLevel == .timeSensitive })
        if case .retract = spy.callLog.first {} else { Issue.record("must retract before issuing") }
    }

    @Test("Readings every 5 minutes keep pushing the first step out: nothing comes due") func steadyReadingsNeverFire() {
        let spy = SpyAlertManager()
        let monitor = NoCGMReadingsMonitor(trioAlertManager: spy)
        for minute in stride(from: 0, through: 60, by: 5) {
            let reading = now.addingTimeInterval(TimeInterval(minute * 60))
            monitor.rearm(lastReading: reading, hasCGM: true, enabled: true, now: reading)
        }
        // every re-arm retracts all eight steps first, and none is ever due sooner than 15 min
        #expect(spy.retractedIdentifiers.count == 13 * 8)
        #expect(delays(spy).min() == 15)
    }

    @Test("Steps already passed are skipped, the rest keep their schedule") func midWindowRearm() {
        let spy = SpyAlertManager()
        let lastReading = now.addingTimeInterval(-40 * 60)
        NoCGMReadingsMonitor(trioAlertManager: spy).rearm(lastReading: lastReading, hasCGM: true, enabled: true, now: now)
        #expect(delays(spy) == [5, 20, 35, 50, 65, 80])
    }

    @Test("Off, no CGM, or no CGM reading at all: retract only") func disabledCases() {
        for (reading, hasCGM, enabled) in [(now, true, false), (now, false, true), (nil, true, true)] as [(Date?, Bool, Bool)] {
            let spy = SpyAlertManager()
            NoCGMReadingsMonitor(trioAlertManager: spy).rearm(lastReading: reading, hasCGM: hasCGM, enabled: enabled, now: now)
            #expect(spy.issuedAlerts.isEmpty)
            #expect(spy.retractedIdentifiers == NoCGMReadingsMonitor.allIDs)
        }
    }

    @Test("Steps are catalogued Time-Sensitive under Glucose Data Stale") func catalogued() {
        let entry = AlertCatalogRegistry.lookup(NoCGMReadingsMonitor.stepID(3))
        #expect(entry?.interruptionLevel == .timeSensitive)
        #expect(entry?.concept == .glucoseDataStale)
    }

    @Test("G7 banner: only in Direct, after 10 min without a reading (or since pairing)") func g7Banner() {
        let nineMin = now.addingTimeInterval(-9 * 60)
        let tenMin = now.addingTimeInterval(-10 * 60)
        #expect(
            !G7DirectBannerPolicy
                .isVisible(isDirect: false, lastReading: tenMin.addingTimeInterval(-3600), pairedAt: nil, now: now)
        )
        #expect(!G7DirectBannerPolicy.isVisible(isDirect: true, lastReading: nineMin, pairedAt: nil, now: now))
        #expect(G7DirectBannerPolicy.isVisible(isDirect: true, lastReading: tenMin, pairedAt: nil, now: now))
        #expect(!G7DirectBannerPolicy.isVisible(isDirect: true, lastReading: nil, pairedAt: nineMin, now: now))
        #expect(G7DirectBannerPolicy.isVisible(isDirect: true, lastReading: nil, pairedAt: tenMin, now: now))
        #expect(!G7DirectBannerPolicy.isVisible(isDirect: true, lastReading: nil, pairedAt: nil, now: now))
    }
}
