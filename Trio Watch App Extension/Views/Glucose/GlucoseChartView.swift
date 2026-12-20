import Charts
import Foundation
import SwiftUI

struct GlucoseChartView: View {
    let state: WatchState
    let glucoseValues: [(date: Date, glucose: Double, color: Color)]

    @State private var timeWindow: TimeWindow = .threeHours

    enum TimeWindow: Int {
        case threeHours = 3
        case sixHours = 6
        case twelveHours = 12
        case twentyFourHours = 24

        var next: TimeWindow {
            switch self {
            case .threeHours: return .sixHours
            case .sixHours: return .twelveHours
            case .twelveHours: return .twentyFourHours
            case .twentyFourHours: return .threeHours
            }
        }
    }

    private var futureOffset: TimeInterval {
        guard state.showForecast else { return 0 }
        let now = Date()
        if state.isForecastCone {
            return forecastConePoints.last?.date.timeIntervalSince(now) ?? (2 * 3600)
        } else {
            let maxLineDate = forecastLinePoints.map(\.date).max()
            return maxLineDate?.timeIntervalSince(now) ?? (2 * 3600)
        }
    }

    private var pastOffset: TimeInterval {
        let totalWindowDuration = Double(timeWindow.rawValue) * 3600
        return -(totalWindowDuration - futureOffset)
    }

    private var xAxisDomain: ClosedRange<Date> {
        let now = Date()
        let startDate = now.addingTimeInterval(pastOffset)
        let endDate = now.addingTimeInterval(futureOffset)
        return startDate ... max(now, endDate)
    }

    private var filteredValues: [(date: Date, glucose: Double, color: Color)] {
        let cutoffDate = Date().addingTimeInterval(pastOffset)
        // Not `Date >=`: see the staleness gate in WatchState (missing on watchOS 27.2 beta).
        let cutoff = cutoffDate.timeIntervalSince1970
        return glucoseValues.filter { $0.date.timeIntervalSince1970 >= cutoff }
    }

    struct ForecastConePoint: Identifiable {
        var id: Date { date }
        var date: Date
        var min: Double
        var max: Double
    }

    struct ForecastLinePoint: Identifiable {
        var id: String { "\(type)-\(date.timeIntervalSince1970)" }
        var type: String
        var date: Date
        var value: Double
    }

    private var forecastConePoints: [ForecastConePoint] {
        guard state.showForecast, state.isForecastCone, let anchorDate = state.forecastStartDate else { return [] }

        let minForecast = state.forecastConeMin
        let maxForecast = state.forecastConeMax
        let count = min(minForecast.count, maxForecast.count)

        var pts: [ForecastConePoint] = []
        for i in 0 ..< count {
            let date = anchorDate.addingTimeInterval(TimeInterval(i * 300))
            let yMin = minForecast[i]
            let yMax = maxForecast[i]

            if yMin == yMax {
                pts.append(ForecastConePoint(date: date, min: yMin - 1, max: yMax + 1))
            } else {
                pts.append(ForecastConePoint(date: date, min: yMin, max: yMax))
            }
        }
        return pts
    }

    private var forecastLinePoints: [ForecastLinePoint] {
        guard state.showForecast, !state.isForecastCone, let anchorDate = state.forecastStartDate else { return [] }

        var pts: [ForecastLinePoint] = []
        for (type, values) in state.forecastLines {
            for i in 0 ..< values.count {
                let date = anchorDate.addingTimeInterval(TimeInterval(i * 300))
                pts.append(ForecastLinePoint(type: type, date: date, value: values[i]))
            }
        }
        return pts
    }

    var glucosePointSize: CGFloat {
        switch timeWindow {
        case .threeHours: return 18
        case .sixHours: return 14
        case .twelveHours: return 10
        case .twentyFourHours: return 6
        }
    }

    private var yRange: WatchChartRange {
        WatchChartRange(
            isMmol: state.glucoseRange.isMmol,
            low: state.lowGlucoseLimit,
            high: state.highGlucoseLimit,
            values: filteredValues.map(\.glucose) +
                forecastConePoints.flatMap { [$0.min, $0.max] } +
                forecastLinePoints.map(\.value)
        )
    }

    private var yAxisDomain: ClosedRange<Double> { yRange.domain }

    /// Round BG steps (25/50/100 mg/dL, 1/2/5 mmol/L) inside Loop's range.
    private var yAxisValues: [Double] { yRange.gridValues }

    private var hourStride: Int { WatchChartRange.hourStride(forWindowHours: timeWindow.rawValue) }

    /// Light, Loop-like chart furniture: faint gridlines, labels at 80% like Loop's.
    private static let gridStroke = StrokeStyle(lineWidth: 0.5)
    private static let gridColor = Color.white.opacity(0.18)
    private static let labelColor = Color.white.opacity(0.8)

    private func formattedYAxisLabel(for glucose: Double) -> String {
        glucose.rounded() == glucose ? "\(Int(glucose))" : String(format: "%.1f", glucose)
    }

    var body: some View {
        VStack(spacing: 0) {
            if filteredValues.isEmpty {
                Text("No glucose readings.").font(.headline)
                Text("Check phone and CGM connectivity.").font(.caption)
            } else {
                Chart {
                    if let band = yRange.band {
                        RectangleMark(
                            xStart: .value("Start", xAxisDomain.lowerBound),
                            xEnd: .value("End", xAxisDomain.upperBound),
                            yStart: .value("Low", band.lowerBound),
                            yEnd: .value("High", band.upperBound)
                        )
                        .foregroundStyle(
                            Color(hue: 120.0 / 360.0, saturation: 0.6, brightness: 0.9)
                                .opacity(0.3)
                        ) // Trio in-range green, Loop-style band
                    }

                    ForEach(filteredValues, id: \.date) { reading in
                        PointMark(
                            x: .value("Time", reading.date),
                            y: .value("Glucose", reading.glucose)
                        )
                        .foregroundStyle(reading.color)
                        .symbolSize(glucosePointSize)
                    }

                    if state.showForecast {
                        // Loop's dashed "now" line between history and forecast.
                        RuleMark(x: .value("Now", Date()))
                            .lineStyle(StrokeStyle(lineWidth: 0.75, dash: [4, 3]))
                            .foregroundStyle(Color.white.opacity(0.45))

                        if state.isForecastCone {
                            ForEach(forecastConePoints) { pt in
                                AreaMark(
                                    x: .value("Time", pt.date),
                                    yStart: .value("Min", pt.min),
                                    yEnd: .value("Max", pt.max)
                                )
                                .foregroundStyle(Color.insulin.opacity(0.3))
                            }
                        } else {
                            ForEach(forecastLinePoints) { pt in
                                LineMark(
                                    x: .value("Time", pt.date),
                                    y: .value("Value", pt.value),
                                    series: .value("Type", pt.type)
                                )
                                .foregroundStyle(by: .value("Type", pt.type))
                                .lineStyle(StrokeStyle(lineWidth: 1.5))
                            }
                        }
                    }
                }
                .chartForegroundStyleScale([
                    "iob": Color.insulin,
                    "zt": Color.ZT,
                    "cob": Color.loopYellow,
                    "uam": Color.UAM
                ])
                .chartLegend(.hidden)
                .chartXAxis {
                    AxisMarks(values: .stride(by: .hour, count: hourStride)) { _ in
                        AxisGridLine(stroke: Self.gridStroke)
                            .foregroundStyle(Self.gridColor)
                        AxisValueLabel(format: .dateTime.hour(), anchor: .top)
                            .font(.caption2)
                            .foregroundStyle(Self.labelColor)
                    }
                }
                .chartXScale(domain: xAxisDomain)
                .chartYAxis {
                    AxisMarks(position: .trailing, values: yAxisValues) { value in
                        AxisGridLine(stroke: Self.gridStroke)
                            .foregroundStyle(Self.gridColor)
                        AxisValueLabel {
                            if let glucose = value.as(Double.self) {
                                Text(formattedYAxisLabel(for: glucose))
                                    .font(.caption2)
                                    .foregroundStyle(Self.labelColor)
                            }
                        }
                    }
                }
                .chartYScale(domain: yAxisDomain)
                .chartPlotStyle { plotContent in
                    plotContent
                        .background(
                            RoundedRectangle(cornerRadius: 12)
                                .fill(Color.clear)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                .overlay(alignment: .topLeading) {
                    // Loop's hours label, top-left inside the plot; tap cycles 3/6/12/24 h.
                    Text("\(timeWindow.rawValue) h")
                        .font(.caption2)
                        .foregroundStyle(Self.labelColor)
                        .padding(.leading, 3)
                }
                .frame(maxHeight: .infinity)
            }
        }
        .padding(.horizontal, 6)
        .onTapGesture {
            withAnimation {
                timeWindow = timeWindow.next
            }
        }
    }
}
