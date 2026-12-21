import G7SensorKit
import SwiftUI

extension Home.RootView {
    /// Shown only while a G7 is connected directly (not through the Dexcom app)
    /// and no reading has arrived for 10 minutes. Read-only: it looks at the
    /// G7's state and opens its settings; it never changes the connection.
    @ViewBuilder var g7DirectBanner: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            if let g7 = state.fetchGlucoseManager?.cgmManager as? G7CGMManager {
                let g7State = g7.state
                let lastReading = g7State.latestReadingTimestamp
                if G7DirectBannerPolicy.isVisible(
                    isDirect: g7State.sessionMode == .direct,
                    lastReading: lastReading,
                    pairedAt: g7State.pairedAt,
                    now: context.date
                ) {
                    banner(minutes: (lastReading ?? g7State.pairedAt).map { Int(context.date.timeIntervalSince($0) / 60) })
                }
            }
        }
    }

    private func banner(minutes: Int?) -> some View {
        Button {
            state.shouldDisplayCGMSetupSheet = true
        } label: {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                VStack(alignment: .leading, spacing: 2) {
                    Text(minutes.map { "No G7 reading for \($0) min (Direct)" } ?? "No G7 reading (Direct)")
                        .font(.subheadline.weight(.semibold))
                    Text(
                        "Use a meter for treatment decisions. If the sensor won't connect, tap here, choose \"Use with the Dexcom App Instead\", then reinstall the Dexcom app and enter the sensor code there."
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
            }
            .padding(10)
            .glassMaterialFill(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 16)
        .accessibilityHint(Text("Opens the Dexcom G7 settings"))
    }
}
