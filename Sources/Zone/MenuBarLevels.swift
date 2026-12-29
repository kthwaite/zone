import AppKit
import CoreText
import ZoneCore

/// The three bars in the menu bar.
struct MenuBarLevels: Equatable {
    private struct Bar: Equatable {
        let name: String
        let percent: Int

        /// The filled height in half points, the smallest step a Retina display shows.
        var steps: Int { Int((Double(percent) / 100 * MenuBarLevels.barSize.height * 2).rounded()) }
    }

    private struct RGB {
        let r, g, b: CGFloat

        init(_ hex: UInt32) {
            r = CGFloat(hex >> 16 & 0xFF) / 255
            g = CGFloat(hex >> 8 & 0xFF) / 255
            b = CGFloat(hex & 0xFF) / 255
        }

        func blended(toward other: RGB, by fraction: CGFloat) -> NSColor {
            NSColor(
                srgbRed: r + (other.r - r) * fraction,
                green: g + (other.g - g) * fraction,
                blue: b + (other.b - b) * fraction,
                alpha: 1
            )
        }
    }

    private static let barSize = NSSize(width: 6, height: 17)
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

    /// Blends green through yellow to red across 0...1, tuned for light and dark menu bars.
    static func barColor(for level: Double, dark: Bool) -> NSColor {
        let clamped = CGFloat(min(max(level, 0), 1))
        let green = RGB(dark ? 0x30D158 : 0x28C24C)
        let yellow = RGB(dark ? 0xFFD60A : 0xF2BD00)
        let red = RGB(dark ? 0xFF453A : 0xEC362C)
        if clamped <= 0.5 {
            return green.blended(toward: yellow, by: clamped * 2)
        }
        return yellow.blended(toward: red, by: (clamped - 0.5) * 2)
    }

    /// Drawn on demand so letters, tracks and bar colours adapt to light and dark menu bars.
    var image: NSImage {
        let barSize = Self.barSize
        let labelWidth: CGFloat = 6.5, labelGap: CGFloat = 1.5, spacing: CGFloat = 5
        let step = labelWidth + labelGap + barSize.width + spacing
        let size = NSSize(width: step * CGFloat(bars.count) - spacing, height: barSize.height)
        let bars = bars
        let image = NSImage(size: size, flipped: false) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            let dark = NSAppearance.currentDrawing().bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            let labelAttributes: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 6, weight: .semibold),
                .foregroundColor: NSColor.labelColor,
            ]
            let inset: CGFloat = 0.5

            for (index, bar) in bars.enumerated() {
                let x = CGFloat(index) * step
                let lines = bar.name.map {
                    CTLineCreateWithAttributedString(NSAttributedString(string: String($0), attributes: labelAttributes))
                }
                let bounds = lines.map { CTLineGetBoundsWithOptions($0, .useGlyphPathBounds) }
                if let first = bounds.first, let last = bounds.last {
                    let topY = barSize.height - inset - first.height / 2
                    let bottomY = inset + last.height / 2
                    let centerX = x + labelWidth / 2
                    for (row, (line, rect)) in zip(lines, bounds).enumerated() {
                        let t = CGFloat(row) / CGFloat(max(lines.count - 1, 1))
                        let targetMidY = topY + (bottomY - topY) * t
                        context.textPosition = CGPoint(x: centerX - rect.midX, y: targetMidY - rect.midY)
                        CTLineDraw(line, context)
                    }
                }

                let track = NSRect(origin: NSPoint(x: x + labelWidth + labelGap, y: 0), size: barSize)
                NSGraphicsContext.saveGraphicsState()
                NSBezierPath(roundedRect: track, xRadius: 1.5, yRadius: 1.5).addClip()
                NSColor.labelColor.withAlphaComponent(0.25).setFill()
                track.fill()
                Self.barColor(for: Double(bar.percent) / 100, dark: dark).setFill()
                NSRect(x: track.minX, y: 0, width: track.width, height: CGFloat(bar.steps) / 2).fill()
                NSGraphicsContext.restoreGraphicsState()
            }
            return true
        }
        image.isTemplate = false
        return image
    }
}
