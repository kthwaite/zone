import SwiftUI
import ZoneCore

struct OverviewView: View {
    let monitor: Monitor
    let reading: SystemReading
    @Binding var hovered: Date?

    var body: some View {
        @Bindable var monitor = monitor
        VStack(alignment: .leading, spacing: 14) {
            ForEach(Metric.allCases) { metric in
                UsageRow(metric: metric, reading: reading, trace: monitor.trace, height: 60, hovered: $hovered) {
                    if metric == .ram {
                        Text("\(Format.memory(reading.memory.used)) of \(Format.memory(reading.memory.total))")
                    }
                }
                .contentShape(.rect)
                .onTapGesture { monitor.tab = metric }
            }
            VStack(alignment: .leading, spacing: 6) {
                network
                TimeAxis(range: $monitor.range, trace: monitor.trace, hovered: hovered)
            }
            Divider().padding(.horizontal, Layout.margin)
            ForEach(monitor.disks) { DiskRow(disk: $0) }
            TimelineView(.everyMinute) { _ in
                Text("Up \(Format.uptime(systemUptime()))").font(.callout).foregroundStyle(.secondary)
            }
            .padding(.horizontal, Layout.margin)
        }
    }

    private var network: some View {
        let sample = hovered.flatMap(monitor.trace.nearest)
        return HStack(alignment: .top, spacing: 0) {
            NetworkChart(trace: monitor.trace, hovered: $hovered).frame(width: Layout.chartWidth)
            Spacer().frame(width: Layout.readingX - Layout.chartWidth)
            VStack(alignment: .leading, spacing: 2) {
                Text("Network").font(.callout).foregroundStyle(.secondary)
                rate("Sent", "arrow.up", sample?.sent ?? reading.network.sent)
                rate("Received", "arrow.down", sample?.received ?? reading.network.received)
            }
            .fixedSize()
        }
        .frame(height: 60)
    }

    private func rate(_ name: String, _ symbol: String, _ value: Double) -> some View {
        HStack(spacing: 4) {
            Image(systemName: symbol).imageScale(.small).foregroundStyle(.secondary)
            Text(Format.rate(value)).monospacedDigit()
        }
        .accessibilityElement()
        .accessibilityLabel(name)
        .accessibilityValue(Format.rate(value))
    }
}

private struct DiskRow: View {
    let disk: Disk

    var body: some View {
        HStack(alignment: .bottom, spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                Text(disk.name).lineLimit(1).truncationMode(.middle)
                Capsule()
                    .fill(Color.primary.opacity(0.15))
                    .overlay(alignment: .leading) {
                        GeometryReader { geometry in
                            Rectangle()
                                .fill(Color.primary.opacity(0.7))
                                .frame(width: geometry.size.width * disk.usedFraction)
                        }
                    }
                    .clipShape(.capsule)
                    .frame(height: 5)
            }
            .frame(width: Layout.chartWidth + Layout.barGap + Layout.barWidth - Layout.margin)
            .padding(.leading, Layout.margin)
            .padding(.trailing, Layout.readingGap)
            VStack(alignment: .leading, spacing: 0) {
                Text(Format.disk(disk.free)).monospacedDigit()
                Text("free of \(Format.disk(disk.total))").font(.caption).foregroundStyle(.secondary)
            }
            .fixedSize()
        }
        .accessibilityElement(children: .combine)
    }
}
