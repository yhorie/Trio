import Combine
import Foundation
import LoopKit
import Swinject

/// Alarms when no CGM reading has arrived for 15 minutes, then again every
/// 15 minutes up to 2 hours (where Not Looping's Critical alarm takes over).
///
/// Built like `NotLoopingMonitor`: every new reading retracts the pending
/// steps and arms a fresh ladder anchored to the latest CGM reading, so the
/// OS delivers the steps even while iOS has Trio suspended. With readings
/// arriving every 5 minutes nothing ever fires, whichever way the CGM is
/// connected; it only fires when readings really stop.
///
/// Read-only towards the CGM: it looks at stored glucose dates and never
/// talks to the CGM manager. Turned off in Device Alarms.
final class NoCGMReadingsMonitor: Injectable {
    @Injected() private var glucoseStorage: GlucoseStorage!
    @Injected() private var trioAlertManager: TrioAlertManager!
    @Injected() private var fetchGlucoseManager: FetchGlucoseManager!
    @Injected() private var broadcaster: Broadcaster!

    static let enabledKey = "noCGMReadingsAlarmEnabled"
    static let settingDidChange = Notification.Name("NoCGMReadingsAlarmSettingDidChange")

    /// Minutes without a CGM reading for each step.
    static let stepMinutes: [Int] = [15, 30, 45, 60, 75, 90, 105, 120]

    static func stepID(_ step: Int) -> Alert.Identifier {
        Alert.Identifier(managerIdentifier: "trio.aps", alertIdentifier: "cgm.noReadings.\(step)")
    }

    static var allIDs: [Alert.Identifier] { stepMinutes.indices.map { stepID($0 + 1) } }

    /// On unless turned off in Device Alarms.
    static var isEnabled: Bool {
        UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true
    }

    private let queue = DispatchQueue(label: "NoCGMReadingsMonitor.queue")
    private var subscriptions = Set<AnyCancellable>()

    init(resolver: Resolver) {
        injectServices(resolver)
        glucoseStorage.updatePublisher
            .receive(on: queue)
            .sink { [weak self] in self?.rearmFromStorage() }
            .store(in: &subscriptions)
        Foundation.NotificationCenter.default.publisher(for: Self.settingDidChange)
            .receive(on: queue)
            .sink { [weak self] _ in self?.rearmFromStorage() }
            .store(in: &subscriptions)
        broadcaster.register(SnoozeObserver.self, observer: self)
        queue.async { [weak self] in self?.rearmFromStorage() }
    }

    /// Test seam: no injection, the caller drives `rearm`.
    init(trioAlertManager: TrioAlertManager) {
        self.trioAlertManager = trioAlertManager
    }

    private func rearmFromStorage() {
        rearm(
            lastReading: glucoseStorage.lastGlucoseDate(),
            hasCGM: fetchGlucoseManager.cgmGlucoseSourceType != .none,
            enabled: Self.isEnabled
        )
    }

    /// Retracts the pending steps, then arms the ones still ahead of `now`.
    /// Nothing is armed without a CGM, without a CGM reading in the last day,
    /// or with the alarm turned off.
    func rearm(lastReading: Date?, hasCGM: Bool, enabled: Bool, now: Date = Date()) {
        for identifier in Self.allIDs {
            trioAlertManager.retractAlert(identifier: identifier)
        }
        guard enabled, hasCGM, let lastReading else { return }

        for (index, minutes) in Self.stepMinutes.enumerated() {
            let remaining = lastReading.addingTimeInterval(TimeInterval(minutes * 60)).timeIntervalSince(now)
            guard remaining > 0 else { continue }
            let content = Alert.Content(
                title: String(localized: "No CGM Readings"),
                body: String(
                    format: String(
                        localized: "No glucose reading for %d min. Check your CGM and phone, and use a meter for treatment decisions."
                    ),
                    minutes
                ),
                acknowledgeActionButtonLabel: String(localized: "OK")
            )
            trioAlertManager.issueAlert(Alert(
                identifier: Self.stepID(index + 1),
                foregroundContent: content,
                backgroundContent: content,
                trigger: .delayed(interval: remaining),
                interruptionLevel: .timeSensitive,
                sound: .sound(name: "honk.caf")
            ))
        }
    }
}

extension NoCGMReadingsMonitor: SnoozeObserver {
    /// A snooze clears pending non-critical notifications; re-arm from the same anchor.
    @MainActor func snoozeDidChange(_: Date) {
        queue.async { [weak self] in self?.rearmFromStorage() }
    }
}

/// When the home screen shows the G7 Direct banner: Direct mode and no
/// reading for 10 minutes (counted from pairing before the first reading).
enum G7DirectBannerPolicy {
    static let threshold: TimeInterval = 10 * 60

    static func isVisible(isDirect: Bool, lastReading: Date?, pairedAt: Date?, now: Date = Date()) -> Bool {
        guard isDirect, let anchor = lastReading ?? pairedAt else { return false }
        return now.timeIntervalSince(anchor) >= threshold
    }
}
