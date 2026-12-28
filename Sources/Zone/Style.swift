import SwiftUI
import ZoneCore

/// Every view shares two columns: a picture on the left that starts at the window's edge, and its reading on
/// the right.
enum Layout {
    static let width: CGFloat = 360
    static let margin: CGFloat = 16
    static let chartWidth: CGFloat = 232
    static let barWidth: CGFloat = 10
    static let barGap: CGFloat = 3
    static let readingGap: CGFloat = 13
    /// Where the reading column begins.
    static let readingX = chartWidth + barGap + barWidth + readingGap
    static let breakdownHeight: CGFloat = 680
}

extension Metric {
    var title: String {
        switch self {
        case .gpu: "GPU"
        case .cpu: "CPU"
        case .ram: "RAM"
        }
    }

    /// Each resource keeps its colour in its chart, its bar and its list of programs.
    var color: Color {
        switch self {
        case .gpu: Color(light: 0x257DE0, dark: 0x338CED)
        case .cpu: Color(light: 0xF47230, dark: 0xE76624)
        case .ram: Color(light: 0x00B894, dark: 0x00A888)
        }
    }

    func share(in sample: Sample) -> Double {
        switch self {
        case .gpu: sample.gpu
        case .cpu: sample.cpu
        case .ram: sample.ram
        }
    }

    func share(in reading: SystemReading) -> Double {
        switch self {
        case .gpu: reading.gpu?.utilization ?? 0
        case .cpu: reading.cpu.load.total
        case .ram: reading.memory.usedFraction
        }
    }
}

extension Color {
    fileprivate init(light: UInt32, dark: UInt32) {
        self.init(nsColor: NSColor(name: nil) { appearance in
            let hex = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(
                srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255, alpha: 1
            )
        })
    }
}

/// The bar from the menu bar, larger.
struct LevelBar: View {
    let level: Double
    let color: Color

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .bottom) {
                Rectangle().fill(color.opacity(0.2))
                Rectangle().fill(color).frame(height: geometry.size.height * min(max(level, 0), 1))
            }
        }
        .clipShape(.rect(cornerRadius: 2.5))
        .accessibilityHidden(true)
    }
}
