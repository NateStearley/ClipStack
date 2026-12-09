import AppKit

/// Sill's menu bar icon: a four-pane window above a wide sill.
enum MenuBarIcon {
    static func make() -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            NSColor.black.set()

            // The sill, wider than the window, which rests on it.
            NSBezierPath(
                roundedRect: NSRect(x: 1, y: 1.5, width: 16, height: 3), xRadius: 1, yRadius: 1
            ).fill()

            // The window frame and its crossbars.
            let frame = NSRect(x: 3.75, y: 5.25, width: 10.5, height: 10.5)
            let outline = NSBezierPath(roundedRect: frame, xRadius: 1.25, yRadius: 1.25)
            outline.lineWidth = 1.5
            outline.stroke()
            let bars = NSBezierPath()
            bars.move(to: NSPoint(x: frame.midX, y: frame.minY))
            bars.line(to: NSPoint(x: frame.midX, y: frame.maxY))
            bars.move(to: NSPoint(x: frame.minX, y: frame.midY))
            bars.line(to: NSPoint(x: frame.maxX, y: frame.midY))
            bars.lineWidth = 1.25
            bars.stroke()
            return true
        }
        // Drawn in black, then tinted by macOS to suit the menu bar.
        image.isTemplate = true
        image.accessibilityDescription = "Sill"
        return image
    }
}
