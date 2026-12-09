import AppKit
import SwiftUI

/// A floating panel that takes the keyboard without activating this app, so the
/// app you were typing in stays in front and receives the paste.
final class PickerPanel: NSPanel {
    var onCommand: ((PickerCommand) -> Void)?
    var onDismiss: (() -> Void)?

    init() {
        super.init(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        level = .popUpMenu
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .utilityWindow
    }

    override var canBecomeKey: Bool { true }

    /// Shows `view` on a Liquid Glass background, or on the frosted material that
    /// macOS 14 and 15 use for their own popovers.
    func setRootView(_ view: some View) {
        contentView = Self.background(containing: view)
    }

    /// `view` on the panel's background. Also used to draw the App Store screenshot.
    static func background(containing view: some View) -> NSView {
        let host = NSHostingView(rootView: view)
        // The panel decides its own size.
        host.sizingOptions = []

        if #available(macOS 26, *) {
            let glass = NSGlassEffectView()
            glass.style = .regular
            glass.cornerRadius = PickerMetrics.cornerRadius
            glass.contentView = host
            // The glass shades slightly past its rounded edge, which would show as
            // square corners. Clipping it lets the window shadow follow the curve.
            glass.wantsLayer = true
            glass.layer?.cornerRadius = PickerMetrics.cornerRadius
            glass.layer?.cornerCurve = .continuous
            glass.layer?.masksToBounds = true
            return glass
        } else {
            return frostedBackground(containing: host)
        }
    }

    private static func frostedBackground(containing host: NSView) -> NSView {
        let background = NSVisualEffectView()
        background.material = .popover
        background.blendingMode = .behindWindow
        background.state = .active
        background.maskImage = roundedMask(radius: PickerMetrics.cornerRadius)

        host.translatesAutoresizingMaskIntoConstraints = false
        background.addSubview(host)
        NSLayoutConstraint.activate([
            host.leadingAnchor.constraint(equalTo: background.leadingAnchor),
            host.trailingAnchor.constraint(equalTo: background.trailingAnchor),
            host.topAnchor.constraint(equalTo: background.topAnchor),
            host.bottomAnchor.constraint(equalTo: background.bottomAnchor),
        ])
        return background
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown {
            // Swallow every key so nothing beeps or reaches the SwiftUI views.
            _ = handle(event)
        } else {
            super.sendEvent(event)
        }
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        handle(event) || super.performKeyEquivalent(with: event)
    }

    override func resignKey() {
        super.resignKey()
        // Clicking anywhere else closes the picker.
        onDismiss?()
    }

    private func handle(_ event: NSEvent) -> Bool {
        guard let command = PickerCommand(
            keyCode: Int(event.keyCode), modifiers: event.modifierFlags
        ) else { return false }
        onCommand?(command)
        return true
    }

    private static func roundedMask(radius: CGFloat) -> NSImage {
        let edge = radius * 2 + 1
        let image = NSImage(size: NSSize(width: edge, height: edge), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        image.resizingMode = .stretch
        return image
    }
}
