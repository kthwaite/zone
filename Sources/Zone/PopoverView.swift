import ServiceManagement
import SwiftUI
import ZoneCore

struct PopoverView: View {
    @Bindable var monitor: Monitor
    /// The time under the pointer. Every chart marks it.
    @State private var hovered: Date?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                TabBar(tab: $monitor.tab)
                Spacer()
                SettingsMenu()
            }
            .padding(.horizontal, Layout.margin)

            if let reading = monitor.reading {
                if let metric = monitor.tab {
                    BreakdownView(monitor: monitor, metric: metric, reading: reading, hovered: $hovered)
                } else {
                    OverviewView(monitor: monitor, reading: reading, hovered: $hovered)
                }
            } else {
                ProgressView().controlSize(.small).frame(maxWidth: .infinity, minHeight: 200)
            }
        }
        .padding(.top, 14)
        .padding(.bottom, monitor.tab == nil ? 14 : 0)
        .frame(width: Layout.width, height: monitor.tab == nil ? nil : Layout.breakdownHeight, alignment: .top)
    }
}

private struct TabBar: View {
    @Binding var tab: Metric?

    var body: some View {
        HStack(spacing: 2) {
            item("Overview", nil, key: "1")
            item("GPU", .gpu, key: "2")
            item("CPU", .cpu, key: "3")
            item("RAM", .ram, key: "4")
        }
        .padding(.leading, -10) // Lines the first label up with the margin.
    }

    private func item(_ title: String, _ value: Metric?, key: KeyEquivalent) -> some View {
        Button { tab = value } label: {
            Text(title)
                .fontWeight(.medium)
                .foregroundStyle(tab == value ? .primary : .secondary)
                .padding(.horizontal, 10)
                .frame(height: 24)
                .background(Color.primary.opacity(tab == value ? 0.12 : 0), in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .keyboardShortcut(key, modifiers: .command)
        .accessibilityAddTraits(tab == value ? .isSelected : [])
    }
}

private struct SettingsMenu: View {
    @State private var opensAtLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        Menu {
            Toggle("Open at Login", isOn: Binding { opensAtLogin } set: { setOpensAtLogin($0) })
            Button("Open Activity Monitor") {
                NSWorkspace.shared.open(URL(filePath: "/System/Applications/Utilities/Activity Monitor.app"))
            }
            Divider()
            Button("Quit Zone") { NSApp.terminate(nil) }
        } label: {
            Image(systemName: "gearshape").foregroundStyle(.secondary)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel("Settings")
    }

    private func setOpensAtLogin(_ enabled: Bool) {
        let service = SMAppService.mainApp
        try? enabled ? service.register() : service.unregister()
        // macOS may hold the request until the user allows it.
        if enabled, service.status != .enabled { SMAppService.openSystemSettingsLoginItems() }
        opensAtLogin = service.status == .enabled
    }
}

/// A resource's history running into its bar, with the reading beside it. While the pointer is over a chart,
/// the bar and the number show that moment instead of now.
struct UsageRow<Detail: View>: View {
    let metric: Metric
    let reading: SystemReading
    let trace: Trace
    let height: CGFloat
    @Binding var hovered: Date?
    @ViewBuilder let detail: Detail

    var body: some View {
        let level = hovered.flatMap(trace.nearest).map(metric.share) ?? metric.share(in: reading)
        HStack(alignment: .top, spacing: 0) {
            UsageChart(metric: metric, trace: trace, hovered: $hovered).frame(width: Layout.chartWidth)
            LevelBar(level: level, color: metric.color)
                .frame(width: Layout.barWidth)
                .padding(.leading, Layout.barGap)
                .padding(.trailing, Layout.readingGap)
            VStack(alignment: .leading, spacing: 0) {
                Text(metric.title).font(.callout).foregroundStyle(.secondary)
                Text(Format.percent(level)).font(.system(size: 24, weight: .medium)).monospacedDigit()
                detail.font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            .fixedSize()
            .accessibilityElement(children: .combine)
        }
        .frame(height: height)
    }
}
