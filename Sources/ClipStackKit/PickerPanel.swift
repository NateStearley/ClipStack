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

    func setRootView(_ view: some View) {
        let background = NSVisualEffectView()
        background.material = .popover
        background.blendingMode = .behindWindow
        background.state = .active
        background.maskImage = Self.roundedMask(radius: 12)

        let host = NSHostingView(rootView: view)
        // The panel decides its own size.
        host.sizingOptions = []
        host.translatesAutoresizingMaskIntoConstraints = false
        background.addSubview(host)
        NSLayoutConstraint.activate([
            host.leadingAnchor.constraint(equalTo: background.leadingAnchor),
            host.trailingAnchor.constraint(equalTo: background.trailingAnchor),
            host.topAnchor.constraint(equalTo: background.topAnchor),
            host.bottomAnchor.constraint(equalTo: background.bottomAnchor),
        ])
        contentView = background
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
