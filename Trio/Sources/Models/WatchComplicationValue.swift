import Foundation
import SwiftUI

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

enum WatchComplicationColorMode: String, CaseIterable, Identifiable, Codable, Hashable {
    case color
    case monochrome

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .color: return String(localized: "Color", comment: "")
        case .monochrome: return String(localized: "Monochrome", comment: "")
        }
    }
}

enum WatchComplicationDefaults {
    static let cornerValue: WatchComplicationValue = .iob
    static let colorMode: WatchComplicationColorMode = .color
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

struct ComplicationRingStop: Codable, Hashable, Sendable {
    var location: Double
    var colorHex: String

    private static let locationKey = "location"
    private static let colorKey = "color"

    init(location: Double, colorHex: String) {
        self.location = location
        self.colorHex = colorHex
    }

    init?(payload: [String: Any]) {
        guard let location = (payload[Self.locationKey] as? NSNumber)?.doubleValue, location.isFinite,
              let colorHex = payload[Self.colorKey] as? String, Color(complicationHex: colorHex) != nil
        else { return nil }
        self.init(location: min(max(location, 0), 1), colorHex: colorHex)
    }

    var payload: [String: Any] {
        [Self.locationKey: location, Self.colorKey: colorHex]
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

    /// Round label/gridline step: the smallest of 25/50/100 mg/dL (1/2/5 mmol/L) that keeps
    /// the scale to about five labels on a watch screen.
    var gridStep: Double {
        let span = domain.upperBound - domain.lowerBound
        let steps: [Double] = isMmol ? [1, 2, 5] : [25, 50, 100]
        return steps.first { span / $0 <= 5 } ?? steps[steps.count - 1]
    }

    /// Y-axis labels and horizontal gridlines: every multiple of `gridStep` inside the domain.
    var gridValues: [Double] {
        let step = gridStep
        var value = (domain.lowerBound / step).rounded(.up) * step
        var values: [Double] = []
        while value <= domain.upperBound + step * 1E-9 {
            values.append(value)
            value += step
        }
        return values
    }

    /// Hours between time labels: 1 h for 3 h, 2 h for 6 h, 4 h for 12 h, 6 h for 24 h windows.
    static func hourStride(forWindowHours hours: Int) -> Int {
        switch hours {
        case ...3: return 1
        case ...6: return 2
        case ...12: return 4
        default: return 6
        }
    }

    /// The user's low-high limits, shaded behind the readings like Loop's target band.
    var band: ClosedRange<Double>? {
        guard let low, let high, low.isFinite, high.isFinite, low < high else { return nil }
        return low ... high
    }
}
