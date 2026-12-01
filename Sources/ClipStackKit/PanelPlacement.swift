import CoreGraphics

/// What the picker is positioned against. The mouse pointer is deliberately not an
/// option: the picker belongs where the user is typing.
public nonisolated enum PickerAnchor: Equatable, Sendable {
    /// The text cursor, or a small text field when the cursor isn't reported.
    /// The picker goes just below or above it.
    case text(CGRect)
    /// A large text area or window that holds the cursor somewhere unknown.
    /// The picker goes in its middle.
    case area(CGRect)
    /// Nothing is known about where the user is typing.
    case unknown
}

/// Works out where the picker goes. All rectangles use AppKit screen coordinates,
/// where y grows upward.
public nonisolated enum PanelPlacement {
    /// The picker's bottom left corner. Next to text, it goes below if it fits, otherwise
    /// above, and otherwise on whichever side has more room. It stays inside `visibleFrame`.
    public static func origin(
        panelSize: CGSize,
        anchor: PickerAnchor,
        visibleFrame: CGRect,
        gap: CGFloat = 6
    ) -> CGPoint {
        let x: CGFloat
        let y: CGFloat

        switch anchor {
        case .text(let text):
            let below = text.minY - gap - panelSize.height
            let above = text.maxY + gap
            if below >= visibleFrame.minY {
                y = below
            } else if above + panelSize.height <= visibleFrame.maxY {
                y = above
            } else {
                let roomBelow = text.minY - visibleFrame.minY
                let roomAbove = visibleFrame.maxY - text.maxY
                y = roomBelow >= roomAbove ? below : above
            }
            // Line the row text up roughly with the cursor.
            x = text.minX - 16
        case .area(let area):
            x = area.midX - panelSize.width / 2
            y = area.midY - panelSize.height / 2
        case .unknown:
            x = visibleFrame.midX - panelSize.width / 2
            y = visibleFrame.midY - panelSize.height / 2
        }

        return CGPoint(
            x: max(visibleFrame.minX, min(x, visibleFrame.maxX - panelSize.width)),
            y: max(visibleFrame.minY, min(y, visibleFrame.maxY - panelSize.height))
        )
    }

    /// Whether a rectangle an app reported for its cursor can be believed. Some apps
    /// answer with an empty, oversized, or unrelated rectangle instead of an error.
    ///
    /// Both rectangles use Accessibility coordinates. `isCursor` means nothing is
    /// selected, so the rectangle should be a thin line.
    public static func isPlausibleCursor(
        _ cursor: CGRect, inElement element: CGRect?, isCursor: Bool = false
    ) -> Bool {
        // Taller than this is a large selection or a whole element, not a line of text.
        guard cursor.height > 0, cursor.height <= (isCursor ? 120 : 400) else { return false }
        if isCursor, cursor.width > 40 { return false }
        // The corner of the main display is a common "don't know".
        guard cursor.origin != .zero else { return false }
        guard let element, !element.isEmpty else { return true }
        // The frame of a whole multi-line element, offered in place of the cursor.
        if element.height > 120, cursor.width >= element.width * 0.9,
           cursor.height >= element.height * 0.9 {
            return false
        }
        let slack: CGFloat = 24
        return element.insetBy(dx: -slack, dy: -slack)
            .contains(CGPoint(x: cursor.minX, y: cursor.midY))
    }

    /// Converts an Accessibility rectangle (origin at the top left of the primary
    /// display, y growing downward) to AppKit coordinates.
    public static func appKitRect(
        fromAccessibility rect: CGRect,
        primaryScreenHeight: CGFloat
    ) -> CGRect {
        CGRect(
            x: rect.minX,
            y: primaryScreenHeight - rect.maxY,
            width: rect.width,
            height: rect.height
        )
    }
}
