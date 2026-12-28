import SwiftUI
import ZoneCore

/// One resource in detail, with the programs using the most of it.
struct BreakdownView: View {
    let monitor: Monitor
    let metric: Metric
    let reading: SystemReading
    @Binding var hovered: Date?

    var body: some View {
        @Bindable var monitor = monitor
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                UsageRow(metric: metric, reading: reading, trace: monitor.trace, height: 96, hovered: $hovered) {
                    ForEach(figures, id: \.self) { Text($0) }
                }
                TimeAxis(range: $monitor.range, trace: monitor.trace, hovered: hovered)
            }
            switch metric {
            case .gpu: EmptyView()
            case .cpu: CoreBars(cores: reading.cpu.cores)
            case .ram: MemoryBar(memory: reading.memory)
            }
            ProgramList(monitor: monitor, metric: metric)
        }
    }

    private var figures: [String] {
        switch metric {
        case .gpu:
            guard let gpu = reading.gpu else { return [] }
            return [
                "\(Format.percent(gpu.renderer)) renderer",
                "\(Format.percent(gpu.tiler)) tiler",
                "\(Format.memory(gpu.memoryInUse)) memory",
            ]
        case .cpu:
            return [
                "\(Format.percent(reading.cpu.load.user)) user",
                "\(Format.percent(reading.cpu.load.system)) system",
            ]
        case .ram:
            let memory = reading.memory
            return [
                "\(Format.memory(memory.used)) of \(Format.memory(memory.total))",
                "\(Format.memory(memory.swapUsed)) swap",
                memory.pressure.title,
            ]
        }
    }
}

/// One small bar per core, grouped by kind.
private struct CoreBars: View {
    let cores: [CPUCore]

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            ForEach(groups, id: \.name) { group in
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 4) {
                        ForEach(group.cores) { core in
                            LevelBar(level: core.usage, color: Metric.cpu.color)
                                .frame(maxWidth: 16)
                                .frame(height: 30)
                                .help("Core \(core.id + 1): \(Format.percent(core.usage))")
                        }
                    }
                    Text(group.name).font(.caption).foregroundStyle(.secondary).fixedSize()
                }
            }
        }
        .padding(.horizontal, Layout.margin)
    }

    private var groups: [(name: String, cores: [CPUCore])] {
        Dictionary(grouping: cores, by: \.cluster)
            .map { cluster, cores in
                let name = switch cluster {
                case "E": "Efficiency"
                case "P": "Performance"
                default: "Cores"
                }
                return (name, cores)
            }
            .sorted { $0.cores[0].id < $1.cores[0].id }
    }
}

/// All of the Mac's memory as one bar, split by what holds it.
private struct MemoryBar: View {
    let memory: MemoryReading

    private struct Part: Identifiable {
        let id: String
        let bytes: UInt64
        let color: Color
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            GeometryReader { geometry in
                HStack(spacing: 2) {
                    ForEach(parts) { part in
                        Rectangle().fill(part.color)
                            .frame(width: geometry.size.width * Double(part.bytes) / Double(max(memory.total, 1)))
                    }
                    Rectangle().fill(Color.primary.opacity(0.08))
                }
                .clipShape(.rect(cornerRadius: 3))
            }
            .frame(height: 12)
            .accessibilityHidden(true)
            Grid(alignment: .leading, horizontalSpacing: 6, verticalSpacing: 4) {
                ForEach([0, 2], id: \.self) { row in
                    GridRow { legend(parts[row]); legend(parts[row + 1]) }
                }
            }
        }
        .padding(.horizontal, Layout.margin)
    }

    private var parts: [Part] {
        let color = Metric.ram.color
        return [
            Part(id: "Apps", bytes: memory.app, color: color),
            Part(id: "Wired", bytes: memory.wired, color: color.opacity(0.65)),
            Part(id: "Compressed", bytes: memory.compressed, color: color.opacity(0.35)),
            Part(id: "Cached files", bytes: memory.cached, color: Color.primary.opacity(0.25)),
        ]
    }

    @ViewBuilder private func legend(_ part: Part) -> some View {
        RoundedRectangle(cornerRadius: 2).fill(part.color).frame(width: 8, height: 8)
        Text(part.id).foregroundStyle(.secondary)
        Text(Format.memory(part.bytes)).monospacedDigit().padding(.trailing, 20)
    }
}

private extension MemoryPressure {
    var title: String {
        switch self {
        case .normal: "Normal pressure"
        case .warning: "High pressure"
        case .critical: "Critical pressure"
        }
    }
}
