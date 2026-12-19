import Foundation

enum WatchComplicationValue: String, CaseIterable, Identifiable, Codable, Hashable {
    case nothing
    case iob
    case cob
    case delta
    case loopAge

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .nothing: return String(localized: "Nothing", comment: "Complication slot shows nothing")
        case .iob: return String(localized: "IOB", comment: "")
        case .cob: return String(localized: "COB", comment: "")
        case .delta: return String(localized: "Delta", comment: "")
        case .loopAge: return String(localized: "Loop Age", comment: "Minutes since the last loop")
        }
    }
}

enum WatchComplicationDefaults {
    static let cornerValue: WatchComplicationValue = .iob
    static let secondaryValue: WatchComplicationValue = .delta
    static let staleMinutes = 15
    static let staleMinutesRange = 10 ... 30
    static let staleMinutesStep = 5
    static let mgdlPerMmol = 18.0182
    static let gaugeRangeMgdl = 45.0 ... 290.0
    static let gaugeRangeMmol = (gaugeRangeMgdl.lowerBound / mgdlPerMmol) ... (gaugeRangeMgdl.upperBound / mgdlPerMmol)

    static func clampedStaleMinutes(_ minutes: Int) -> Int {
        min(max(minutes, staleMinutesRange.lowerBound), staleMinutesRange.upperBound)
    }
}

/// Y range of the watch glucose chart, chosen the way Loop's watch chart does it
/// (LoopKit/Loop, WatchApp Extension/Models/GlucoseChartData.swift, chartableGlucoseRange):
/// start from 75-150 mg/dL (4-8 mmol/L), widen to include the target limits, readings and
/// forecast, then round outward to 25 mg/dL (1 mmol/L) steps, never below 0.
struct WatchChartRange {
    let isMmol: Bool
    let low: Double?
    let high: Double?
    let values: [Double]

    private var minimumSpan: ClosedRange<Double> { isMmol ? 4 ... 8 : 75 ... 150 }
    private var increment: Double { isMmol ? 1 : 25 }

    var domain: ClosedRange<Double> {
        let limits = band.map { [$0.lowerBound, $0.upperBound] } ?? []
        let points = (values + limits).filter(\.isFinite)
        let lowest = min(minimumSpan.lowerBound, points.min() ?? minimumSpan.lowerBound)
        let highest = max(minimumSpan.upperBound, points.max() ?? minimumSpan.upperBound)
        return max(0, (lowest / increment).rounded(.down) * increment) ... (highest / increment).rounded(.up) * increment
    }

    /// The user's low-high limits, shaded behind the readings like Loop's target band.
    var band: ClosedRange<Double>? {
        guard let low, let high, low.isFinite, high.isFinite, low < high else { return nil }
        return low ... high
    }
}
