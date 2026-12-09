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

    func color(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat, _ alpha: CGFloat = 1) -> NSColor {
        NSColor(srgbRed: red, green: green, blue: blue, alpha: alpha)
    }

    // The wall.
    let tile = box(100, 100, 824, 824, 186)
    NSGradient(starting: color(0.64, 0.78, 0.70), ending: color(0.42, 0.58, 0.52))!
        .draw(in: tile, angle: -90)
    tile.addClip()
    // The window and sill are laid out a little high; this centers them.
    NSGraphicsContext.current!.cgContext.translateBy(x: 0, y: -32 * scale)

    // The window: a white frame around sky.
    color(0, 0, 0, 0.12).setFill()
    box(270, 352, 500, 500, 44).fill()
    color(0.99, 0.99, 0.97).setFill()
    box(262, 364, 500, 500, 44).fill()
    let glass = box(298, 400, 428, 428, 16)
    NSGradient(starting: color(0.32, 0.58, 0.96), ending: color(0.74, 0.88, 1.0))!
        .draw(in: glass, angle: -90)
    // A soft reflection across the glass.
    NSGraphicsContext.saveGraphicsState()
    glass.addClip()
    let shine = NSBezierPath()
    shine.move(to: NSPoint(x: 298 * scale, y: 640 * scale))
    shine.line(to: NSPoint(x: 520 * scale, y: 828 * scale))
    shine.line(to: NSPoint(x: 610 * scale, y: 828 * scale))
    shine.line(to: NSPoint(x: 298 * scale, y: 560 * scale))
    shine.close()
    color(1, 1, 1, 0.22).setFill()
    shine.fill()
    NSGraphicsContext.restoreGraphicsState()
    // The crossbars.
    color(0.99, 0.99, 0.97).setFill()
    box(496, 400, 32, 428, 0).fill()
    box(298, 598, 428, 32, 0).fill()

    // The sill: much wider than the window, with a lit top and a shaded front.
    color(0, 0, 0, 0.16).setFill()
    box(176, 236, 672, 40, 20).fill()
    color(0.64, 0.40, 0.22).setFill()
    box(172, 262, 680, 70, 18).fill()
    color(0.86, 0.62, 0.40).setFill()
    box(172, 318, 680, 52, 18).fill()

    NSGraphicsContext.restoreGraphicsState()
    return bitmap.representation(using: .png, properties: [:])!
}

for size in [16, 32, 128, 256, 512] {
    try draw(pixels: size).write(to: output.appending(path: "icon_\(size)x\(size).png"))
    try draw(pixels: size * 2).write(to: output.appending(path: "icon_\(size)x\(size)@2x.png"))
}
