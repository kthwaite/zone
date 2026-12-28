// Draws the app icon. Usage: swift scripts/make-icon.swift Resources/AppIcon.icns [Resources/AppIcon.png]
import AppKit

let output = URL(filePath: CommandLine.arguments[1])

func draw(pixels: Int, padded: Bool = true) -> Data {
    let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    )!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    let inset: CGFloat = padded ? 0 : 100
    let unit = CGFloat(pixels) / (1024 - inset * 2)
    func fill(_ rect: NSRect, radius: CGFloat, _ color: NSColor) {
        color.setFill()
        let scaled = NSRect(
            x: (rect.minX - inset) * unit, y: (rect.minY - inset) * unit,
            width: rect.width * unit, height: rect.height * unit
        )
        NSBezierPath(roundedRect: scaled, xRadius: radius * unit, yRadius: radius * unit).fill()
    }
    let blue = NSColor(srgbRed: 0x33 / 255, green: 0x8C / 255, blue: 0xED / 255, alpha: 1)
    fill(NSRect(x: 100, y: 100, width: 824, height: 824), radius: 185, NSColor(white: 0.1, alpha: 1))
    for (index, level) in [0.4, 0.85, 0.6].enumerated() {
        let x = 262 + CGFloat(index) * 190
        fill(NSRect(x: x, y: 272, width: 120, height: 480), radius: 28, blue.withAlphaComponent(0.25))
        fill(NSRect(x: x, y: 272, width: 120, height: 480 * level), radius: 28, blue)
    }
    return bitmap.representation(using: .png, properties: [:])!
}

if output.pathExtension == "png" {
    try draw(pixels: 256, padded: false).write(to: output)
    exit(0)
}

let iconset = FileManager.default.temporaryDirectory.appending(path: "Zone-\(UUID().uuidString).iconset")
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: iconset) }

for size in [16, 32, 128, 256, 512] {
    try draw(pixels: size).write(to: iconset.appending(path: "icon_\(size)x\(size).png"))
    try draw(pixels: size * 2).write(to: iconset.appending(path: "icon_\(size)x\(size)@2x.png"))
}
let convert = try Process.run(URL(filePath: "/usr/bin/iconutil"), arguments: ["-c", "icns", iconset.path, "-o", output.path])
convert.waitUntilExit()
if convert.terminationStatus == 0, CommandLine.arguments.count > 2 {
    try draw(pixels: 256, padded: false).write(to: URL(filePath: CommandLine.arguments[2]))
}
exit(convert.terminationStatus)
