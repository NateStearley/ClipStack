// Draws the app icon. Usage: swift make-icon.swift <output.iconset>
import AppKit

let output = URL(filePath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

func draw(pixels: Int) -> Data {
    let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    )!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)

    // Everything is laid out on a 1024-point canvas.
    let scale = CGFloat(pixels) / 1024
    func box(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ radius: CGFloat) -> NSBezierPath {
        NSBezierPath(
            roundedRect: NSRect(x: x * scale, y: y * scale, width: width * scale, height: height * scale),
            xRadius: radius * scale, yRadius: radius * scale
        )
    }

    NSGradient(
        starting: NSColor(srgbRed: 0.36, green: 0.42, blue: 0.96, alpha: 1),
        ending: NSColor(srgbRed: 0.18, green: 0.20, blue: 0.62, alpha: 1)
    )!.draw(in: box(100, 100, 824, 824, 186), angle: -90)

    // The clipboard.
    NSColor.white.setFill()
    box(292, 220, 440, 548, 56).fill()
    NSColor(srgbRed: 0.80, green: 0.83, blue: 0.98, alpha: 1).setFill()
    box(402, 724, 220, 92, 34).fill()

    // The stack of entries, with the first one selected.
    NSColor(srgbRed: 0.31, green: 0.36, blue: 0.90, alpha: 1).setFill()
    box(344, 568, 336, 92, 26).fill()
    NSColor(srgbRed: 0.80, green: 0.83, blue: 0.93, alpha: 1).setFill()
    box(344, 438, 336, 92, 26).fill()
    box(344, 308, 336, 92, 26).fill()

    NSGraphicsContext.restoreGraphicsState()
    return bitmap.representation(using: .png, properties: [:])!
}

for size in [16, 32, 128, 256, 512] {
    try draw(pixels: size).write(to: output.appending(path: "icon_\(size)x\(size).png"))
    try draw(pixels: size * 2).write(to: output.appending(path: "icon_\(size)x\(size)@2x.png"))
}
