import CoreGraphics

/// Works out where the picker goes. All rectangles use AppKit screen coordinates,
/// where y grows upward.
public nonisolated enum PanelPlacement {
    /// Places the panel just above `anchor` (the text cursor). If there isn't room,
    /// it goes below, and it always stays inside `visibleFrame`.
    public static func origin(
        panelSize: CGSize,
        anchor: CGRect,
        visibleFrame: CGRect,
        gap: CGFloat = 8
    ) -> CGPoint {
        let above = anchor.maxY + gap
        let below = anchor.minY - gap - panelSize.height

        var y = above
        if above + panelSize.height > visibleFrame.maxY, below >= visibleFrame.minY {
            y = below
        }
        // Line the row text up roughly with the cursor.
        let x = anchor.minX - 16

        return CGPoint(
            x: max(visibleFrame.minX, min(x, visibleFrame.maxX - panelSize.width)),
            y: max(visibleFrame.minY, min(y, visibleFrame.maxY - panelSize.height))
        )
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
