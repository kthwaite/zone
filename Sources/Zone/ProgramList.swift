import SwiftUI
import ZoneCore

/// The programs using the most of a resource. A row opens to show the processes behind it.
struct ProgramList: View {
    let monitor: Monitor
    let metric: Metric

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text("Programs").fontWeight(.medium)
                Spacer()
                if metric != .ram {
                    Text("Share of whole \(metric.title)").font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, Layout.margin)

            if let programs = monitor.programs {
                if programs.isEmpty {
                    Text("No programs are using the \(metric.title).")
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, Layout.margin)
                }
                ScrollViewReader { scroller in
                    ScrollView {
                        VStack(spacing: 2) {
                            ForEach(programs) { usage in
                                ProgramRow(
                                    usage: usage, metric: metric, scale: programs.map(\.value).max() ?? 0,
                                    isOpen: monitor.openProgram == usage.id
                                ) {
                                    withAnimation(.snappy(duration: 0.2)) { monitor.toggle(usage) }
                                }
                            }
                        }
                        .padding(.horizontal, Layout.margin - 8)
                        .padding(.bottom, 10)
                    }
                    .scrollIndicators(.never) // The list runs off the bottom edge, which shows that it scrolls.
                    .scrollBounceBehavior(.basedOnSize)
                    .onChange(of: monitor.openProgram) { _, opened in
                        // A row opened near the bottom would otherwise open out of sight.
                        guard let opened, let index = programs.firstIndex(where: { $0.id == opened }), index > 3
                        else { return }
                        withAnimation(.snappy(duration: 0.2)) { scroller.scrollTo(opened, anchor: .top) }
                    }
                }
            } else {
                ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

private struct ProgramRow: View {
    let usage: ProgramUsage
    let metric: Metric
    /// The value that fills the row's width.
    let scale: Double
    let isOpen: Bool
    let toggle: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Button { if usage.hasDetails { toggle() } } label: {
                HStack(spacing: 7) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(isOpen ? 90 : 0))
                        .opacity(usage.hasDetails ? 1 : 0)
                        .frame(width: 9)
                    ProgramIcon(program: usage.program)
                    Text(usage.program.name).lineLimit(1).layoutPriority(1)
                    if let summary = usage.summary ?? (usage.program.isPartOfMacOS ? "macOS" : nil) {
                        Text(summary).font(.callout).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    Text(metric.format(usage.value)).monospacedDigit().layoutPriority(1)
                }
                .padding(.horizontal, 8)
                .frame(height: 28)
                .background(alignment: .leading) { ShareFill(share: usage.value / scale, color: metric.color) }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint(usage.hasDetails ? (isOpen ? "Hides its processes" : "Shows its processes") : "")

            if isOpen {
                ProcessList(usage: usage, metric: metric)
                    .padding(.leading, 24)
                    .padding(.bottom, 6)
            }
        }
    }
}

private struct ProcessList: View {
    let usage: ProgramUsage
    let metric: Metric
    @State private var showsAll = false

    private static let limit = 8

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(showsAll ? usage.processes[...] : usage.processes.prefix(Self.limit)) { process in
                ProcessRow(process: process, metric: metric, total: usage.value)
            }
            let rest = usage.processes.dropFirst(Self.limit)
            if !showsAll, !rest.isEmpty {
                Button("Show \(rest.count) more, using \(metric.format(rest.reduce(0) { $0 + $1.value }))") {
                    showsAll = true
                }
                .buttonStyle(.link)
                .font(.callout)
                .padding(.horizontal, 8)
                .padding(.top, 2)
            }
        }
    }
}

private struct ProcessRow: View {
    let process: ProcessUsage
    let metric: Metric
    /// What the whole program uses. The row is filled by this process's share of it.
    let total: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text(process.detail.title).lineLimit(1).truncationMode(.middle).layoutPriority(1)
                if let folder {
                    Text("in \((folder as NSString).lastPathComponent)").foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 4)
                Text(metric.format(process.value)).monospacedDigit().layoutPriority(1)
            }
            .font(.callout)
            .padding(.horizontal, 8)
            .frame(height: 22)
            .background(alignment: .leading) { ShareFill(share: process.value / total, color: metric.color) }

            VStack(alignment: .leading, spacing: 2) {
                if !process.detail.origin.isEmpty {
                    Text("From \(process.detail.origin.joined(separator: " › "))").font(.caption).lineLimit(2)
                }
                if let command = process.detail.command {
                    Text(command)
                        .font(.system(size: 10, design: .monospaced))
                        .lineLimit(3)
                        .textSelection(.enabled)
                }
            }
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
            .padding(.bottom, hasMore ? 6 : 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .help([folder, process.detail.command, "Process \(process.id)"].compactMap(\.self).joined(separator: "\n"))
        .accessibilityElement(children: .combine)
    }

    private var hasMore: Bool { !process.detail.origin.isEmpty || process.detail.command != nil }

    private var folder: String? {
        process.detail.directory.map { ($0 as NSString).abbreviatingWithTildeInPath }
    }
}

/// A row's background, filled in proportion to its value.
private struct ShareFill: View {
    let share: Double
    let color: Color

    var body: some View {
        GeometryReader { geometry in
            RoundedRectangle(cornerRadius: 5)
                .fill(color.opacity(0.28))
                .frame(width: max(geometry.size.width * (share.isFinite ? min(max(share, 0), 1) : 0), 3))
        }
        .accessibilityHidden(true)
    }
}

private struct ProgramIcon: View {
    let program: Program
    private static var icons: [String: NSImage] = [:]

    var body: some View {
        Group {
            if program.isApp {
                Image(nsImage: icon).resizable()
            } else {
                // Every command has the same Finder icon, so a quiet symbol says as much.
                Image(systemName: program.isPartOfMacOS ? "gearshape" : "terminal").foregroundStyle(.secondary)
            }
        }
        .frame(width: 18, height: 18)
        .accessibilityHidden(true)
    }

    private var icon: NSImage {
        if let icon = Self.icons[program.id] { return icon }
        let icon = NSWorkspace.shared.icon(forFile: program.path)
        Self.icons[program.id] = icon
        return icon
    }
}

private extension Metric {
    func format(_ value: Double) -> String {
        self == .ram ? Format.fineMemory(UInt64(value)) : Format.finePercent(value)
    }
}
