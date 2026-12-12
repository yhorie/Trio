import SwiftUI
import UserNotifications
import WatchKit

@main struct TrioWatchApp: App {
    @Environment(\.scenePhase) private var scenePhase
    private let state = WatchState()

    init() {
        WatchNotificationHandler.shared.configure()
    }

    var body: some Scene {
        WindowGroup {
            TrioMainWatchView(state: state)
        }
        .onChange(of: scenePhase) { _, newScenePhase in
            if newScenePhase == .background {
                Task {
                    await WatchLogger.shared.flushPersistedLogs()
                }
                WatchBackgroundRefresh.schedule()
            }
        }
        .backgroundTask(.appRefresh) { _ in
            await WatchBackgroundRefresh.refresh(state)
        }
        .backgroundTask(.watchConnectivity) {
            await WatchBackgroundRefresh.settle(state)
        }
    }
}

@MainActor enum WatchBackgroundRefresh {
    private static let interval: TimeInterval = 15 * 60
    private static let settleTimeout: TimeInterval = 5
    private static let settlePoll: TimeInterval = 0.25

    static func schedule() {
        WKApplication.shared().scheduleBackgroundRefresh(
            withPreferredDate: Date(timeIntervalSinceNow: interval),
            userInfo: nil
        ) { error in
            if let error = error {
                Task { await WatchLogger.shared.log("Background refresh scheduling failed: \(error)") }
            }
        }
    }

    static func refresh(_ state: WatchState) async {
        Task { await WatchLogger.shared.log("Background refresh ran") }
        schedule()
        await settle(state)
        state.ingestReceivedApplicationContext()
        await settle(state)
    }

    static func settle(_ state: WatchState) async {
        let deadline = Date(timeIntervalSinceNow: settleTimeout)
        repeat {
            do {
                try await Task.sleep(for: .seconds(settlePoll))
            } catch {
                return
            }
        } while state.isAwaitingDelivery && Date() < deadline
    }
}
