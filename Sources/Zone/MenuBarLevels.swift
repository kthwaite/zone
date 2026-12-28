import AppKit
import ZoneCore

/// The three bars in the menu bar.
struct MenuBarLevels: Equatable {
    private struct Bar: Equatable {
        let name: String
        let percent: Int

        /// The filled height in half points, the smallest step a Retina display shows.
        var steps: Int { Int((Double(percent) / 100 * MenuBarLevels.barSize.height * 2).rounded()) }
    }

    private static let barSize = NSSize(width: 6, height: 15)
    private var bars: [Bar]

    /// Redrawing a menu bar item is costly for macOS, so this says when it can be skipped.
    func looksDifferent(from other: MenuBarLevels?) -> Bool {
        bars.map(\.steps) != other?.bars.map(\.steps)
    }

    init(_ reading: SystemReading?) {
        func bar(_ name: String, _ share: Double?) -> Bar {
            Bar(name: name, percent: Int(((share ?? 0) * 100).rounded()))
        }
        bars = [
            bar("GPU", reading?.gpu?.utilization),
            bar("CPU", reading?.cpu.load.total),
            bar("RAM", reading?.memory.usedFraction),
        ]
    }

    var summary: String {
        bars.map { "\($0.name) \($0.percent)%" }.joined(separator: ", ")
    }

    /// A template image, so macOS colours it to suit the menu bar.
    var image: NSImage {
        let barSize = Self.barSize
        let letterWidth: CGFloat = 8, spacing: CGFloat = 5
        let step = letterWidth + barSize.width + spacing
        let size = NSSize(width: step * CGFloat(bars.count) - spacing, height: barSize.height)
        let bars = bars
        let image = NSImage(size: size, flipped: false) { _ in
            for (index, bar) in bars.enumerated() {
                let x = CGFloat(index) * step
                NSAttributedString(string: String(bar.name.prefix(1)), attributes: [
                    .font: NSFont.systemFont(ofSize: 9, weight: .semibold),
                    .foregroundColor: NSColor.black,
                ]).draw(at: NSPoint(x: x, y: -2))

                let track = NSRect(origin: NSPoint(x: x + letterWidth, y: 0), size: barSize)
                NSGraphicsContext.saveGraphicsState()
                NSBezierPath(roundedRect: track, xRadius: 1.5, yRadius: 1.5).addClip()
                NSColor.black.withAlphaComponent(0.25).setFill()
                track.fill()
                NSColor.black.setFill()
                NSRect(x: track.minX, y: 0, width: track.width, height: CGFloat(bar.steps) / 2).fill()
                NSGraphicsContext.restoreGraphicsState()
            }
            return true
        }
        image.isTemplate = true
        return image
    }
}
