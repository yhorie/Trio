import SwiftUI
import WidgetKit

enum ComplicationKind: String, CaseIterable, Identifiable {
    case glucose
    case gauge
    case iob
    case chart
    case loop

    var id: String { rawValue }

    var widgetKind: String {
        switch self {
        case .glucose: return "TrioGlucoseComplication"
        case .gauge: return "TrioGaugeComplication"
        case .iob: return "TrioIobComplication"
        case .chart: return "TrioChartComplication"
        case .loop: return "TrioLoopComplication"
        }
    }

    var displayName: String {
        switch self {
        case .glucose: return String(localized: "Trio Glucose", comment: "Name of the glucose watch complication")
        case .gauge: return String(localized: "Trio Gauge", comment: "Name of the glucose ring watch complication")
        case .iob: return String(localized: "Trio IOB", comment: "Name of the insulin on board watch complication")
        case .chart: return String(localized: "Trio Chart", comment: "Name of the glucose chart watch complication")
        case .loop: return String(localized: "Trio Loop", comment: "Name of the loop status watch complication")
        }
    }

    var summary: String {
        switch self {
        case .glucose:
            return String(
                localized: "Glucose and trend. Small Line sits under the glucose on circular slots, Corner Label on corners.",
                comment: "Description of the glucose watch complication"
            )
        case .gauge:
            return String(
                localized: "Glucose inside a ring that fills from low to high. Rectangular slots add Small Line, IOB and COB.",
                comment: "Description of the glucose ring watch complication"
            )
        case .iob:
            return String(
                localized: "Insulin on board first, with COB and glucose alongside. Fixed layout; only Mark Stale After applies.",
                comment: "Description of the insulin on board watch complication"
            )
        case .chart:
            return String(
                localized: "Glucose, the Small Line and IOB next to the last three hours of readings. Rectangular slots only.",
                comment: "Description of the glucose chart watch complication"
            )
        case .loop:
            return String(
                localized: "Shows if Trio is looping. Green: looped in the last 5 minutes. Yellow: up to 10 minutes ago. Red: longer ago. Below is the time of the last loop.",
                comment: "Description of the loop status watch complication"
            )
        }
    }

    var slots: [ComplicationSlot] {
        switch self {
        case .chart: return [.rectangular]
        case .gauge: return [.corner, .circular, .rectangular]
        case .glucose,
             .iob,
             .loop: return [.corner, .circular, .rectangular, .inline]
        }
    }
}

enum ComplicationSlot {
    case corner
    case circular
    case rectangular
    case inline
}

struct ComplicationRendering {
    var referenceDate: Date
    var isPlaceholder = false
    var fullColor = true
}

struct ComplicationModel {
    static let staleText = Color(white: 0.65)
    static let loopGreen = Color(complicationHex: "#6FCF97") ?? .green
    static let loopYellow = Color(complicationHex: "#FFC145") ?? .yellow
    static let loopRed = Color(complicationHex: "#EB5757") ?? .red

    let kind: ComplicationKind
    let displayedState: ComplicationState
    let isStale: Bool
    let isLoopStale: Bool
    let isLoopUnknown: Bool
    let isPlaceholder: Bool
    let referenceDate: Date
    let fullColor: Bool

    init(kind: ComplicationKind, state: ComplicationState, rendering: ComplicationRendering) {
        self.kind = kind
        referenceDate = rendering.referenceDate
        isPlaceholder = rendering.isPlaceholder
        fullColor = rendering.fullColor
        isStale = !isPlaceholder && state.isStale(at: referenceDate)
        isLoopStale = !isPlaceholder && state.isLoopStale(at: referenceDate)
        isLoopUnknown = !isPlaceholder && state.loopDate == nil
        var shown = state
        shown.lastLoopTime = state.loopAgeText(at: referenceDate)
        if isLoopStale {
            shown.iob = ComplicationState.missingValue
            shown.cob = ComplicationState.missingValue
        }
        displayedState = shown
    }

    var glucoseColor: Color {
        if isStale { return Self.staleText }
        return fullColor ? displayedState.glucoseColor : .primary
    }

    var glucoseTextColor: Color {
        if isStale { return Self.staleText }
        return fullColor && !displayedState.isMonochrome ? displayedState.glucoseColor : .primary
    }

    var valueColor: Color { isStale || isLoopStale || isLoopUnknown ? Self.staleText : .primary }

    var loopLineColor: Color { isLoopStale || isLoopUnknown ? Self.staleText : .primary }

    var statusLine: String {
        if isStale { return ageText }
        if isLoopStale { return "loop \(displayedState.lastLoopTime)" }
        return "COB \(displayedState.cob)"
    }

    var dimColor: Color { isStale ? Self.staleText : .primary }

    var trendArrow: String { isStale ? "" : displayedState.trendArrow }

    var glucoseText: String {
        isStale ? ComplicationState.missingValue : displayedState.glucose
    }

    var glucoseWithArrow: String {
        trendArrow.isEmpty ? glucoseText : "\(glucoseText)\(trendArrow)"
    }

    var glucoseWithArrowText: Text {
        Text(glucoseText).foregroundStyle(glucoseTextColor) + Text(trendArrow).foregroundStyle(.primary)
    }

    var cornerMainText: String {
        switch kind {
        case .iob: return displayedState.iob
        case .gauge: return glucoseText
        case .chart,
             .glucose: return glucoseWithArrow
        case .loop: return loopTimeText
        }
    }

    var loopFreshness: ComplicationState.LoopFreshness {
        displayedState.loopFreshness(at: referenceDate)
    }

    var loopColor: Color {
        switch loopFreshness {
        case .fresh: return Self.loopGreen
        case .late: return Self.loopYellow
        case .overdue: return Self.loopRed
        case .unknown: return Self.staleText
        }
    }

    /// The slash tells red from green without color.
    var loopSymbol: String { loopFreshness == .overdue ? "iphone.slash" : "iphone" }

    var loopTimeText: String {
        guard let time = displayedState.loopTime(at: referenceDate) else { return ComplicationState.missingValue }
        return time.formatted(.timeOfDay.hour(.defaultDigits(amPM: .omitted)))
    }

    var ageText: String {
        if isPlaceholder { return "\(ComplicationState.missingValue) min" }
        return "\(displayedState.minutesAgo(at: referenceDate)) min"
    }

    var iobText: String { displayedState.iob == ComplicationState.missingValue ? displayedState.iob : "\(displayedState.iob) U" }
    var cobText: String { displayedState.cob == ComplicationState.missingValue ? displayedState.cob : "\(displayedState.cob) g" }

    var secondaryText: String {
        isStale ? ageText : displayedState.plainText(for: displayedState.secondaryValue)
    }

    var secondaryTextBesideArrow: String {
        isStale ? ageText : displayedState.plainText(for: displayedState.secondaryValue, withArrow: trendArrow.isEmpty)
    }

    var cornerText: String {
        isStale ? ageText : displayedState.labelledText(for: displayedState.cornerValue, withArrow: trendArrow.isEmpty)
    }

    var gaugeValue: Double {
        displayedState.gaugeValue ?? (displayedState.gaugeRange.lowerBound + displayedState.gaugeRange.upperBound) / 2
    }

    /// One solid colour for the ring: the latest reading's colour on Trio's chart (no rainbow gradient).
    var gaugeColor: Color {
        if isStale || !fullColor || displayedState.gaugeValue == nil { return Self.staleText }
        return pointColor(displayedState.history.last)
    }

    /// How the Trio Chart draws one reading: colour by range in full colour; on a tinted face,
    /// in-range dim and small, out-of-range brighter, larger and tinted. The latest is largest.
    struct DotStyle: Equatable {
        let key: String
        let color: Color
        let size: CGFloat
        let accented: Bool
    }

    func dotStyle(for glucose: Double, isLatest: Bool) -> DotStyle {
        let zone = displayedState.chartZone(of: glucose)
        let outOfRange = zone != .inRange
        let size: CGFloat = isLatest ? 5 : (outOfRange ? 3 : 2.5)
        let key = "\(zone.rawValue)\(isLatest ? "-latest" : "")"
        if isStale { return DotStyle(key: key, color: Self.staleText, size: size, accented: false) }
        if fullColor {
            let color: Color = switch zone {
            case .low: Self.loopRed
            case .high: Self.loopYellow
            case .inRange: Self.loopGreen
            }
            return DotStyle(key: key, color: color, size: size, accented: false)
        }
        let accented = outOfRange || isLatest
        return DotStyle(key: key, color: Color.primary.opacity(accented ? 1 : 0.5), size: size, accented: accented)
    }

    /// A reading's colour on Trio's chart; falls back to the glucose text colour.
    func pointColor(_ point: ComplicationPoint?) -> Color {
        if isStale { return Self.staleText }
        guard fullColor else { return .primary }
        return point?.colorHex.flatMap { Color(complicationHex: $0) } ?? glucoseColor
    }
}

private struct GlucoseRingGauge: View {
    let model: ComplicationModel
    let fontSize: CGFloat

    var body: some View {
        Gauge(value: model.gaugeValue, in: model.displayedState.gaugeRange) {
            Text("BG")
        } currentValueLabel: {
            Text(model.glucoseText)
                .font(.system(size: fontSize, weight: .bold))
                .minimumScaleFactor(0.5)
                .foregroundStyle(model.glucoseTextColor)
        }
        .gaugeStyle(.accessoryCircular)
        .tint(model.gaugeColor)
    }
}

private struct LabelledValue: View {
    let model: ComplicationModel
    let label: String
    let value: String
    let size: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: -2) {
            Text(label)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(model.dimColor)
            Text(value)
                .font(.system(size: size, weight: .bold))
                .foregroundStyle(model.valueColor)
        }
    }
}

struct ComplicationCircularContent: View {
    let model: ComplicationModel

    var body: some View {
        Group {
            switch model.kind {
            case .chart,
                 .glucose:
                glucose
            case .gauge:
                GlucoseRingGauge(model: model, fontSize: 16)
            case .iob:
                iob
            case .loop:
                loop
            }
        }
        .fontDesign(.rounded)
        .lineLimit(1)
        .minimumScaleFactor(0.6)
    }

    private var loop: some View {
        VStack(spacing: 0) {
            Text("Loop")
                .font(.system(size: 9, weight: .semibold))
            Image(systemName: model.loopSymbol)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(model.loopColor)
            Text(model.loopTimeText)
                .font(.system(size: 11, weight: .semibold))
        }
        .padding(.horizontal, 2)
    }

    private var glucose: some View {
        VStack(spacing: -2) {
            Text(model.glucoseText)
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(model.glucoseTextColor)
            Text(model.secondaryText)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(model.dimColor)
        }
        .padding(.horizontal, 2)
    }

    private var iob: some View {
        VStack(spacing: -1) {
            Text("IOB")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(model.dimColor)
            Text(model.displayedState.iob)
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(model.valueColor)
            Text(model.statusLine)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(model.dimColor)
        }
        .padding(.horizontal, 2)
    }
}

struct ComplicationCornerMain: View {
    let model: ComplicationModel

    var body: some View {
        Group {
            switch model.kind {
            case .loop:
                Image(systemName: model.loopSymbol)
                    .resizable()
                    .scaledToFit()
                    .fontWeight(.semibold)
                    .foregroundStyle(model.loopColor)
                    .padding(4)
            case .iob:
                Text(model.cornerMainText).foregroundStyle(model.valueColor)
            case .gauge:
                Text(model.cornerMainText).foregroundStyle(model.glucoseTextColor)
            case .chart,
                 .glucose:
                model.glucoseWithArrowText
            }
        }
        .font(.system(size: 20, weight: .bold, design: .rounded))
        .minimumScaleFactor(0.6)
        .lineLimit(1)
    }
}

struct ComplicationCornerLabel: View {
    let model: ComplicationModel

    var body: some View {
        switch model.kind {
        case .gauge:
            Gauge(value: model.gaugeValue, in: model.displayedState.gaugeRange) {
                Text("BG")
            } currentValueLabel: {
                Text(model.glucoseText)
            } minimumValueLabel: {
                Text(model.displayedState.gaugeRange.lowerBound, format: .number.precision(.fractionLength(0)))
            } maximumValueLabel: {
                Text(model.displayedState.gaugeRange.upperBound, format: .number.precision(.fractionLength(0)))
            }
            .tint(model.gaugeColor)
        case .iob:
            Text(
                model.isStale || model.isLoopStale
                    ? model.statusLine
                    : "COB \(model.cobText) · \(model.glucoseText)"
            )
        case .chart,
             .glucose:
            Text(model.cornerText)
        case .loop:
            Text("Loop \(model.loopTimeText)")
        }
    }
}

struct ComplicationRectangularContent: View {
    let model: ComplicationModel

    var body: some View {
        Group {
            switch model.kind {
            case .glucose:
                glucose
            case .gauge:
                gauge
            case .iob:
                iob
            case .chart:
                chart
            case .loop:
                loop
            }
        }
        .fontDesign(.rounded)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var glucoseLine: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(model.glucoseText)
                .font(.system(size: 24, weight: .bold))
                .foregroundStyle(model.glucoseTextColor)
            if !model.isStale {
                Text(model.displayedState.trendArrow)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.primary)
                Text(model.displayedState.delta)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(model.dimColor)
            }
        }
    }

    private var ageLine: some View {
        Text("\(model.ageText) ago · loop \(model.displayedState.lastLoopTime)")
            .font(.system(size: 11))
            .foregroundStyle(model.dimColor)
    }

    private var glucose: some View {
        VStack(alignment: .leading, spacing: 1) {
            glucoseLine
            Text("IOB \(model.iobText) · COB \(model.cobText)")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(model.valueColor)
            ageLine
        }
    }

    private var gauge: some View {
        HStack(spacing: 8) {
            GlucoseRingGauge(model: model, fontSize: 14)
                .frame(width: 48, height: 48)
            VStack(alignment: .leading, spacing: 1) {
                Text(model.secondaryText)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(model.valueColor)
                Text("IOB \(model.iobText)")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(model.valueColor)
                Text("COB \(model.cobText)")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(model.dimColor)
            }
            Spacer(minLength: 0)
        }
    }

    private var iob: some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                LabelledValue(model: model, label: "IOB", value: model.iobText, size: 22)
                LabelledValue(model: model, label: "COB", value: model.cobText, size: 22)
            }
            HStack(spacing: 4) {
                model.glucoseWithArrowText
                    .font(.system(size: 14, weight: .bold))
                Text(
                    model.isStale
                        ? "\(model.ageText) ago"
                        : "\(model.displayedState.delta) · loop \(model.displayedState.lastLoopTime)"
                )
                .font(.system(size: 11))
                .foregroundStyle(model.loopLineColor)
            }
        }
    }

    private var loop: some View {
        HStack(spacing: 8) {
            Image(systemName: model.loopSymbol)
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(model.loopColor)
            VStack(alignment: .leading, spacing: 1) {
                Text("Last loop")
                    .font(.system(size: 13, weight: .semibold))
                Text(model.loopTimeText)
                    .font(.system(size: 22, weight: .bold))
            }
            Spacer(minLength: 0)
        }
    }

    private var chart: some View {
        HStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 0) {
                model.glucoseWithArrowText
                    .font(.system(size: 20, weight: .bold))
                    .complicationAccent()
                Text(model.secondaryTextBesideArrow)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(model.dimColor)
                Text(
                    model.displayedState.secondaryValue == .iob
                        ? "COB \(model.displayedState.cob)"
                        : "IOB \(model.displayedState.iob)"
                )
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(model.valueColor)
            }
            .minimumScaleFactor(0.6)
            .fixedSize(horizontal: true, vertical: false)
            ComplicationSparkline(model: model)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

struct ComplicationInlineContent: View {
    let model: ComplicationModel

    var body: some View {
        if model.kind == .loop {
            Text(Image(systemName: model.loopSymbol)) + Text(" \(model.loopTimeText)")
        } else {
            Text(text)
        }
    }

    private var text: String {
        switch model.kind {
        case .iob:
            return model.isStale
                ? "IOB \(model.iobText) · \(model.ageText) ago"
                : "IOB \(model.iobText) · COB \(model.cobText) · \(model.glucoseWithArrow)"
        case .chart,
             .gauge,
             .glucose,
             .loop:
            return model.isStale
                ? "\(model.glucoseText) · \(model.ageText) ago"
                : "\(model.glucoseWithArrow) \(model.displayedState.delta) · IOB \(model.displayedState.iob)"
        }
    }
}

struct ComplicationChartScale {
    private static let inset: CGFloat = 3

    let size: CGSize
    let timeRange: ClosedRange<TimeInterval>
    let valueRange: ClosedRange<Double>

    /// Position along `length` for `fraction` (0...1), never NaN or infinite: a
    /// zero-size slot or an empty span puts everything in the middle instead.
    private static func place(_ fraction: Double, along length: CGFloat) -> CGFloat {
        let usable = max(0, length - inset * 2)
        guard fraction.isFinite, length.isFinite else { return max(0, length) / 2 }
        return inset + CGFloat(min(max(fraction, 0), 1)) * usable
    }

    func horizontalPosition(of timestamp: TimeInterval) -> CGFloat {
        let span = timeRange.upperBound - timeRange.lowerBound
        return Self.place(span > 0 ? (timestamp - timeRange.lowerBound) / span : .nan, along: size.width)
    }

    func verticalPosition(of glucose: Double) -> CGFloat {
        let span = valueRange.upperBound - valueRange.lowerBound
        return Self.place(span > 0 ? 1 - (glucose - valueRange.lowerBound) / span : .nan, along: size.height)
    }

    func position(of point: ComplicationPoint) -> CGPoint {
        CGPoint(x: horizontalPosition(of: point.timestamp), y: verticalPosition(of: point.glucose))
    }
}

/// In-app previews have no watch face to tint them; this stands in for the face's accent colour.
private struct ComplicationPreviewAccentKey: EnvironmentKey {
    static let defaultValue: Color? = nil
}

extension EnvironmentValues {
    var complicationPreviewAccent: Color? {
        get { self[ComplicationPreviewAccentKey.self] }
        set { self[ComplicationPreviewAccentKey.self] = newValue }
    }
}

/// On a tinted face only accented parts take the face colour; the rest stays white. Lets the Trio
/// Chart tint just what matters (the number, out-of-range and latest readings), not the whole slot.
private struct ComplicationAccent: ViewModifier {
    @Environment(\.complicationPreviewAccent) private var previewAccent

    func body(content: Content) -> some View {
        if let previewAccent {
            content.colorMultiply(previewAccent)
        } else {
            content.widgetAccentable()
        }
    }
}

extension View {
    func complicationAccent() -> some View { modifier(ComplicationAccent()) }
}

struct ComplicationSparkline: View {
    let model: ComplicationModel

    /// Shaded low-high band, neutral so the green in-range dots read against it rather than into it.
    private var bandColor: Color {
        if model.isStale { return Color.gray.opacity(0.2) }
        return Color.primary.opacity(0.14)
    }

    private var history: [ComplicationPoint] { model.displayedState.chartPoints }
    private var band: ClosedRange<Double> { model.displayedState.inRangeBand }

    private var valueRange: ClosedRange<Double> { model.displayedState.chartValueRange }

    private var timeRange: ClosedRange<TimeInterval> {
        let end = model.displayedState.date.timeIntervalSince1970
        return (end - ComplicationState.chartWindow) ... end
    }

    var body: some View {
        GeometryReader { geometry in
            if history.count >= 2 {
                // the guide labels sit in a gutter to the right, clear of the latest reading
                let plot = CGSize(width: max(0, geometry.size.width - Self.labelGutter), height: geometry.size.height)
                chart(scale: ComplicationChartScale(size: plot, timeRange: timeRange, valueRange: valueRange))
                    .frame(width: geometry.size.width, height: geometry.size.height, alignment: .topLeading)
                    .clipped()
            } else {
                Text("no data")
                    .font(.system(size: 10, design: .rounded))
                    .foregroundStyle(ComplicationModel.staleText)
                    .frame(width: geometry.size.width, height: geometry.size.height)
            }
        }
    }

    /// Faint guide lines, kept well under the band and dots so the slot stays uncluttered.
    private var guideColor: Color {
        model.isStale ? Color.gray.opacity(0.3) : Color.primary.opacity(0.35)
    }

    /// Kept to a handful of shapes (band, one guide path, one dot path per colour) rather than
    /// a view per reading: a widget renders every timeline entry, and watchOS gives it little memory.
    private func chart(scale: ComplicationChartScale) -> some View {
        ZStack(alignment: .topLeading) {
            inRangeBand(scale: scale)
            Path { path in
                for value in model.displayedState.chartGuideValues {
                    let y = scale.verticalPosition(of: value)
                    path.move(to: CGPoint(x: 0, y: y))
                    path.addLine(to: CGPoint(x: scale.size.width, y: y))
                }
            }
            .stroke(guideColor, style: StrokeStyle(lineWidth: 0.5, dash: [2, 2]))
            ForEach(model.displayedState.chartGuideValues, id: \.self) { value in
                Text(Self.guideLabel(value))
                    .font(.system(size: 7, weight: .medium, design: .rounded))
                    .foregroundStyle(model.isStale ? ComplicationModel.staleText : Color.primary.opacity(0.55))
                    .fixedSize()
                    .frame(height: 9)
                    .offset(x: scale.size.width + 2, y: scale.verticalPosition(of: value) - 4.5)
            }
            Text("3h")
                .font(.system(size: 8, weight: .medium, design: .rounded))
                .foregroundStyle(model.isStale ? ComplicationModel.staleText : Color.primary.opacity(0.6))
                .padding(.leading, 3)
            // One dot per reading coloured by range (green in range, yellow high, red low); on a
            // tinted face in-range dots stay dim white and only out-of-range and the latest take the tint.
            ForEach(dotGroups(scale: scale), id: \.key) { group in
                if group.accented {
                    group.path.fill(group.color).complicationAccent()
                } else {
                    group.path.fill(group.color)
                }
            }
        }
    }

    static let labelGutter: CGFloat = 15

    static func guideLabel(_ value: Double) -> String {
        value.rounded() == value ? "\(Int(value))" : String(format: "%.1f", value)
    }

    private struct DotGroup {
        let key: String
        let color: Color
        let accented: Bool
        let path: Path
    }

    private func dotGroups(scale: ComplicationChartScale) -> [DotGroup] {
        var order: [String] = []
        var paths: [String: Path] = [:]
        var styles: [String: ComplicationModel.DotStyle] = [:]
        for (index, point) in history.enumerated() {
            let style = model.dotStyle(for: point.glucose, isLatest: index == history.count - 1)
            let key = style.key
            if paths[key] == nil {
                order.append(key)
                paths[key] = Path()
                styles[key] = style
            }
            let center = scale.position(of: point)
            let size = style.size
            paths[key]?.addEllipse(in: CGRect(x: center.x - size / 2, y: center.y - size / 2, width: size, height: size))
        }
        return order.compactMap { key in
            styles[key].map { DotGroup(key: key, color: $0.color, accented: $0.accented, path: paths[key] ?? Path()) }
        }
    }

    private func inRangeBand(scale: ComplicationChartScale) -> some View {
        let top = scale.verticalPosition(of: band.upperBound)
        let bottom = scale.verticalPosition(of: band.lowerBound)
        return RoundedRectangle(cornerRadius: 2)
            .fill(bandColor)
            .frame(width: max(0, scale.size.width), height: max(1, bottom - top))
            .offset(y: top)
    }
}

struct ComplicationPreview: View {
    let kind: ComplicationKind
    let slot: ComplicationSlot
    let state: ComplicationState
    /// Renders as a tinted face would, in this accent colour; nil is full colour.
    var tint: Color? = nil

    private static let watchBackground = Color(white: 0.12)

    private var model: ComplicationModel {
        ComplicationModel(
            kind: kind,
            state: state,
            rendering: ComplicationRendering(referenceDate: state.date, fullColor: tint == nil)
        )
    }

    var body: some View {
        Group {
            switch slot {
            case .circular:
                circular
            case .rectangular:
                rectangular
            case .corner:
                corner
            case .inline:
                EmptyView()
            }
        }
        .environment(\.colorScheme, .dark)
        .environment(\.complicationPreviewAccent, tint)
    }

    private var circular: some View {
        ZStack {
            Circle().fill(Self.watchBackground)
            ComplicationCircularContent(model: model)
                .padding(4)
        }
        .frame(width: 66, height: 66)
    }

    private var rectangular: some View {
        ComplicationRectangularContent(model: model)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .frame(width: 172, height: 66)
            .background(RoundedRectangle(cornerRadius: 12).fill(Self.watchBackground))
    }

    private var corner: some View {
        VStack(spacing: 2) {
            ComplicationCornerMain(model: model)
            cornerLabel
        }
        .padding(6)
        .frame(width: 80, height: 66)
        .background(RoundedRectangle(cornerRadius: 12).fill(Self.watchBackground))
    }

    @ViewBuilder private var cornerLabel: some View {
        if kind == .gauge {
            Gauge(value: model.gaugeValue, in: state.gaugeRange) { EmptyView() }
                .gaugeStyle(.accessoryLinear)
                .tint(model.gaugeColor)
                .frame(width: 56)
        } else {
            ComplicationCornerLabel(model: model)
                .font(.system(size: 9, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
        }
    }
}
