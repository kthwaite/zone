import Charts
import SwiftUI
import ZoneCore

/// GPU, CPU or RAM use from 0 to 100%. It has no labels of its own: it ends at a `LevelBar` of the same height,
/// which gives the scale.
struct UsageChart: View {
    let metric: Metric
    let trace: Trace
    @Binding var hovered: Date?

    var body: some View {
        Chart {
            ForEach(trace.points) { point in
                AreaMark(
                    x: .value("Time", point.sample.date),
                    y: .value("Usage", metric.share(in: point.sample)),
                    series: .value("Segment", point.segment)
                )
                .foregroundStyle(LinearGradient(
                    colors: [metric.color.opacity(0.45), metric.color.opacity(0.08)],
                    startPoint: .top, endPoint: .bottom
                ))
                .alignsMarkStylesWithPlotArea()
                LineMark(
                    x: .value("Time", point.sample.date),
                    y: .value("Usage", metric.share(in: point.sample)),
                    series: .value("Segment", point.segment)
                )
                .foregroundStyle(metric.color)
                .lineStyle(StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
            }
            if let sample = hovered.flatMap(trace.nearest) {
                HoverRule(date: sample.date)
                HoverDot(date: sample.date, value: metric.share(in: sample), color: metric.color)
            }
        }
        .chartYScale(domain: 0...1)
        .chartYAxis { gridlines(at: [0, 0.5, 1]) }
        .timeChart(trace, hovered: $hovered)
        .accessibilityLabel("\(metric.title) usage over time")
    }
}

/// Sent data rises from the middle line and received data hangs below it, matching the arrows beside them.
struct NetworkChart: View {
    let trace: Trace
    @Binding var hovered: Date?

    var body: some View {
        let peak = trace.points.map { max($0.sample.received, $0.sample.sent) }.max() ?? 0
        let limit = Format.axisLimit(forRate: peak)
        Chart {
            ForEach(trace.points) { point in
                area("Sent", point, point.sample.sent, opacity: 0.45)
                area("Received", point, -point.sample.received, opacity: 0.8)
            }
            if let sample = hovered.flatMap(trace.nearest) {
                HoverRule(date: sample.date)
            }
        }
        .chartYScale(domain: -limit...limit)
        .chartYAxis { gridlines(at: [0]) }
        .timeChart(trace, hovered: $hovered)
        .overlay(alignment: .topLeading) {
            Text("Up to \(Format.rate(limit))")
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .padding(.leading, Layout.margin)
                .allowsHitTesting(false)
        }
        .accessibilityLabel("Network traffic over time")
    }

    private func area(_ name: String, _ point: Trace.Point, _ rate: Double, opacity: Double) -> some ChartContent {
        AreaMark(
            x: .value("Time", point.sample.date),
            y: .value("Rate", rate),
            series: .value("Direction", "\(name) \(point.segment)"),
            stacking: .unstacked
        )
        .foregroundStyle(Color.primary.opacity(opacity))
    }
}

@AxisContentBuilder
private func gridlines(at values: [Double]) -> some AxisContent {
    AxisMarks(values: values) { _ in
        AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5)).foregroundStyle(Color.primary.opacity(0.12))
    }
}

private struct HoverRule: ChartContent {
    let date: Date

    var body: some ChartContent {
        RuleMark(x: .value("Time", date))
            .lineStyle(StrokeStyle(lineWidth: 1))
            .foregroundStyle(Color.primary.opacity(0.5))
    }
}

private struct HoverDot: ChartContent {
    let date: Date
    let value: Double
    let color: Color

    var body: some ChartContent {
        PointMark(x: .value("Time", date), y: .value("Value", value))
            .symbolSize(40)
            .foregroundStyle(color)
    }
}

private extension View {
    /// The time axis and pointer tracking that every chart shares.
    func timeChart(_ trace: Trace, hovered: Binding<Date?>) -> some View {
        self
            .chartXScale(domain: trace.domain)
            .chartXAxis(.hidden)
            .chartLegend(.hidden)
            .chartOverlay { chart in
                GeometryReader { geometry in
                    Rectangle().fill(.clear).contentShape(.rect).onContinuousHover { phase in
                        guard case .active(let point) = phase, let plot = chart.plotFrame else {
                            hovered.wrappedValue = nil
                            return
                        }
                        hovered.wrappedValue = chart.value(atX: point.x - geometry[plot].minX)
                    }
                }
            }
    }
}

/// Labels the ends of the time axis. The start is also the control that changes it.
struct TimeAxis: View {
    @Binding var range: TimeRange
    let trace: Trace
    let hovered: Date?

    var body: some View {
        HStack {
            Menu {
                Picker("Time range", selection: $range) {
                    ForEach(TimeRange.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } label: {
                HStack(spacing: 3) {
                    Text(range.startLabel)
                    Image(systemName: "chevron.down").imageScale(.small)
                }
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel("Time range")
            .accessibilityValue(range.title)
            Spacer()
            if let sample = hovered.flatMap(trace.nearest) {
                Text(sample.date, format: .dateTime.hour().minute().second()).monospacedDigit()
            } else {
                Text("Now")
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.leading, Layout.margin)
        .frame(width: Layout.chartWidth + Layout.barGap + Layout.barWidth)
    }
}

private extension TimeRange {
    var title: String {
        switch self {
        case .fiveMinutes: "Last 5 minutes"
        case .oneHour: "Last hour"
        case .oneDay: "Last 24 hours"
        }
    }

    var startLabel: String {
        switch self {
        case .fiveMinutes: "5 min ago"
        case .oneHour: "1 hour ago"
        case .oneDay: "24 hours ago"
        }
    }
}
