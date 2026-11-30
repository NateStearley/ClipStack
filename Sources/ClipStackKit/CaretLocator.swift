import AppKit
import ApplicationServices

/// Finds where the user is typing, using the Accessibility API.
enum CaretLocator {
    /// The text cursor's rectangle in AppKit coordinates. Falls back to the focused
    /// text field, then to the mouse pointer, for apps that don't report a cursor.
    static func anchorRect() -> CGRect {
        if AXIsProcessTrusted(), let rect = accessibilityRect(),
           let primary = NSScreen.screens.first {
            let converted = PanelPlacement.appKitRect(
                fromAccessibility: rect,
                primaryScreenHeight: primary.frame.height
            )
            if NSScreen.screens.contains(where: { $0.frame.intersects(converted.insetBy(dx: -1, dy: -1)) }) {
                return converted
            }
        }
        return CGRect(origin: NSEvent.mouseLocation, size: .zero)
    }

    private static func accessibilityRect() -> CGRect? {
        let system = AXUIElementCreateSystemWide()
        // Don't let an unresponsive app delay the picker.
        AXUIElementSetMessagingTimeout(system, 0.25)

        // Electron apps only build their accessibility tree when asked to.
        if let app = NSWorkspace.shared.frontmostApplication {
            let element = AXUIElementCreateApplication(app.processIdentifier)
            AXUIElementSetMessagingTimeout(element, 0.25)
            AXUIElementSetAttributeValue(element, "AXManualAccessibility" as CFString, kCFBooleanTrue)
        }

        guard let focused = element(system, kAXFocusedUIElementAttribute) else { return nil }
        if let caret = caretRect(in: focused) { return caret }

        // A small focused element is probably the text field itself. A large one
        // (a whole document or web page) says nothing about where the cursor is.
        if let frame = frame(of: focused), frame.height <= 120 { return frame }
        return nil
    }

    private static func caretRect(in element: AXUIElement) -> CGRect? {
        guard let value = axValue(element, kAXSelectedTextRangeAttribute) else { return nil }
        var selection = CFRange()
        guard AXValueGetValue(value, .cfRange, &selection) else { return nil }

        if let rect = bounds(of: selection, in: element), rect.height > 0 { return rect }

        // Many apps give no size for an empty selection, so measure the
        // character before the cursor and use its right edge.
        guard selection.location > 0 else { return nil }
        let previous = CFRange(location: selection.location - 1, length: 1)
        guard let rect = bounds(of: previous, in: element), rect.height > 0 else { return nil }
        return CGRect(x: rect.maxX, y: rect.minY, width: 0, height: rect.height)
    }

    private static func bounds(of range: CFRange, in element: AXUIElement) -> CGRect? {
        var range = range
        guard let parameter = AXValueCreate(.cfRange, &range) else { return nil }
        var result: CFTypeRef?
        let status = AXUIElementCopyParameterizedAttributeValue(
            element, kAXBoundsForRangeParameterizedAttribute as CFString, parameter, &result
        )
        guard status == .success, let result, CFGetTypeID(result) == AXValueGetTypeID() else {
            return nil
        }
        var rect = CGRect.zero
        guard AXValueGetValue(result as! AXValue, .cgRect, &rect) else { return nil }
        return rect
    }

    private static func frame(of element: AXUIElement) -> CGRect? {
        guard let positionValue = axValue(element, kAXPositionAttribute),
              let sizeValue = axValue(element, kAXSizeAttribute) else { return nil }
        var position = CGPoint.zero
        var size = CGSize.zero
        guard AXValueGetValue(positionValue, .cgPoint, &position),
              AXValueGetValue(sizeValue, .cgSize, &size) else { return nil }
        return CGRect(origin: position, size: size)
    }

    private static func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(element, name as CFString, &value)
        return status == .success ? value : nil
    }

    private static func element(_ element: AXUIElement, _ name: String) -> AXUIElement? {
        guard let value = attribute(element, name),
              CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    private static func axValue(_ element: AXUIElement, _ name: String) -> AXValue? {
        guard let value = attribute(element, name),
              CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        return (value as! AXValue)
    }
}
