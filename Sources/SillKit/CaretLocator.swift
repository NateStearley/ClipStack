import AppKit
import ApplicationServices
import os

/// Connects `CursorFinder` to the running apps through the Accessibility API.
enum CaretLocator {
    private static let log = Logger(
        subsystem: "io.github.natestearley.ClipStack", category: "placement"
    )

    /// Where the user last clicked in another app, in AppKit coordinates.
    private static var lastClick: (location: CGPoint, time: Date)?
    private static var clickMonitor: Any?

    /// Browsers built on Chromium, matched by the start of their bundle identifier so
    /// that beta and canary versions count too.
    private static let chromiumBrowsers = [
        "com.google.Chrome", "org.chromium.Chromium", "com.microsoft.edgemac",
        "com.brave.Browser", "com.vivaldi.Vivaldi", "com.operasoftware.Opera",
        "company.thebrowser.",  // Arc and Dia
    ]

    /// How long one request may wait for another app to answer.
    fileprivate static let messagingTimeout: Float = 0.25
    /// A request that fails after this long ran into the timeout: the app is stuck.
    fileprivate static let stuckAfter: Duration = .milliseconds(200)

    /// Remembers clicks, for apps that don't report their text cursor. Only the latest
    /// position is held, in memory. Watching mouse clicks needs no extra permission.
    static func startTrackingClicks() {
        guard clickMonitor == nil else { return }
        clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown) { _ in
            MainActor.assumeIsolated { lastClick = (NSEvent.mouseLocation, Date()) }
        }
    }

    /// Asks an app to describe its text to Accessibility. Chromium browsers and Electron
    /// apps only do so when asked, and need a moment, so call this as soon as an app
    /// comes to the front.
    /// - Returns: `false` if the app didn't answer in time.
    @discardableResult
    static func prepare(_ app: NSRunningApplication) -> Bool {
        guard AXIsProcessTrusted() else { return true }
        let element = application(app)
        // Electron's switch.
        let start = ContinuousClock.now
        AXUIElementSetAttributeValue(element, "AXManualAccessibility" as CFString, kCFBooleanTrue)
        // A stuck app won't answer the next request either.
        guard ContinuousClock.now - start < stuckAfter else { return false }

        // Chromium's switch, the one screen readers use. Only browsers get it, because
        // in other apps it can disturb how windows move and resize.
        if let identifier = app.bundleIdentifier,
           chromiumBrowsers.contains(where: identifier.hasPrefix) {
            AXUIElementSetAttributeValue(
                element, "AXEnhancedUserInterface" as CFString, kCFBooleanTrue
            )
        }
        return true
    }

    /// Where to put the picker, in AppKit coordinates. See `CursorFinder` for the order
    /// of preference. The current mouse position is never used.
    ///
    /// If only a rough position is available at first, this asks again for a fraction of
    /// a second, because some apps are slow to describe their text.
    static func anchor() async -> PickerAnchor {
        let app = NSWorkspace.shared.frontmostApplication
        let name = app?.bundleIdentifier ?? "unknown"
        guard AXIsProcessTrusted() else {
            log.notice("Anchor: no Accessibility permission in \(name, privacy: .public)")
            return .unknown
        }
        guard let primaryHeight = NSScreen.screens.first?.frame.height else { return .unknown }

        // Accessibility and AppKit differ only in which way y grows, so this goes both ways.
        func flipped(_ rect: CGRect) -> CGRect {
            PanelPlacement.appKitRect(fromAccessibility: rect, primaryScreenHeight: primaryHeight)
        }

        // An old click says little about where the cursor is now.
        let click = lastClick.flatMap { click in
            click.time.timeIntervalSinceNow > -300
                ? flipped(CGRect(origin: click.location, size: .zero)).origin
                : nil
        }

        var finder = CursorFinder<SystemNode>()
        finder.isOnScreen = { rect in
            let converted = flipped(rect).insetBy(dx: -1, dy: -1)
            return NSScreen.screens.contains { $0.frame.intersects(converted) }
        }

        let (result, attempts) = await retrying(
            after: [.milliseconds(40), .milliseconds(80), .milliseconds(160)],
            budget: .milliseconds(500),
            attempt: { look(in: app, using: finder, lastClick: click) },
            isSettled: { $0.precision != .rough }
        )

        // Records which method worked, never any text, to diagnose apps that misbehave.
        log.notice(
            "Anchor: \(result.method, privacy: .public) in \(name, privacy: .public), attempts \(attempts)"
        )
        if let missing = result.missingCursor {
            log.notice("No cursor: \(missing, privacy: .public)")
        }

        return switch result.anchor {
        case .text(let rect): .text(flipped(rect))
        case .area(let rect): .area(flipped(rect))
        case .unknown: .unknown
        }
    }

    private static func look(
        in app: NSRunningApplication?,
        using finder: CursorFinder<SystemNode>,
        lastClick: CGPoint?
    ) -> CursorFinder<SystemNode>.Result {
        let system = AXUIElementCreateSystemWide()
        // Don't let an unresponsive app delay the picker.
        AXUIElementSetMessagingTimeout(system, messagingTimeout)
        let patience = Patience()
        if let app, !prepare(app) { patience.isSpent = true }

        let appNode = app.map { SystemNode(element: application($0), patience: patience) }
        // Some apps only answer when asked directly rather than system-wide.
        let focused = SystemNode(element: system, patience: patience)
            .value("AXFocusedUIElement") as? SystemNode
            ?? appNode?.value("AXFocusedUIElement") as? SystemNode
        let window = appNode?.value("AXFocusedWindow") as? SystemNode

        return finder.find(focused: focused, window: window, lastClick: lastClick)
    }

    private static func application(_ app: NSRunningApplication) -> AXUIElement {
        let element = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(element, messagingTimeout)
        return element
    }
}

/// Shared by every element in one lookup. Once a request to the app times out, the
/// rest answer `nil` at once, so a stuck app costs one timeout rather than one each.
private final class Patience {
    var isSpent = false
}

/// A real interface element, converting between Accessibility's types and Swift's.
private struct SystemNode: AccessibilityNode {
    let element: AXUIElement
    let patience: Patience

    func value(_ attribute: String) -> Any? {
        var result: CFTypeRef?
        guard ask({ AXUIElementCopyAttributeValue(element, attribute as CFString, &result) }),
              let result else { return nil }
        return swiftValue(result)
    }

    func value(_ attribute: String, for parameter: Any) -> Any? {
        guard let parameter = Self.accessibilityValue(parameter) else { return nil }
        var result: CFTypeRef?
        guard ask({
            AXUIElementCopyParameterizedAttributeValue(
                element, attribute as CFString, parameter, &result
            )
        }), let result else { return nil }
        return swiftValue(result)
    }

    func read(_ attributes: [String]) -> [Any?] {
        var result: CFArray?
        guard ask({
            AXUIElementCopyMultipleAttributeValues(
                element, attributes as CFArray, AXCopyMultipleAttributeOptions(rawValue: 0), &result
            )
        }), let result, case let list = result as NSArray as [AnyObject],
            list.count == attributes.count
        else {
            // Not every app answers a combined request.
            return attributes.map(value)
        }
        return list.map { item -> Any? in
            // An attribute the element lacks comes back as an error in its place.
            if item is NSNull { return nil }
            if CFGetTypeID(item) == AXValueGetTypeID(),
               AXValueGetType(item as! AXValue) == .axError { return nil }
            return swiftValue(item)
        }
    }

    /// Makes a request unless the app has already shown it isn't answering.
    /// - Returns: Whether the request succeeded.
    private func ask(_ request: () -> AXError) -> Bool {
        guard !patience.isSpent else { return false }
        let start = ContinuousClock.now
        let status = request()
        if status == .cannotComplete, ContinuousClock.now - start >= CaretLocator.stuckAfter {
            patience.isSpent = true
        }
        return status == .success
    }

    private func swiftValue(_ value: CFTypeRef) -> Any {
        switch CFGetTypeID(value) {
        case AXUIElementGetTypeID():
            return SystemNode(element: value as! AXUIElement, patience: patience)
        case CFArrayGetTypeID():
            return (value as! [CFTypeRef]).map(swiftValue)
        case CFBooleanGetTypeID():
            return CFBooleanGetValue((value as! CFBoolean))
        case CFNumberGetTypeID():
            return (value as! NSNumber).intValue
        case CFStringGetTypeID():
            return value as! String
        case AXValueGetTypeID():
            return Self.unwrap(value as! AXValue) ?? value
        default:
            // Text markers and marker ranges are opaque.
            return value
        }
    }

    private static func unwrap(_ value: AXValue) -> Any? {
        switch AXValueGetType(value) {
        case .cgRect:
            var rect = CGRect.zero
            return AXValueGetValue(value, .cgRect, &rect) ? rect : nil
        case .cgPoint:
            var point = CGPoint.zero
            return AXValueGetValue(value, .cgPoint, &point) ? point : nil
        case .cgSize:
            var size = CGSize.zero
            return AXValueGetValue(value, .cgSize, &size) ? size : nil
        case .cfRange:
            var range = CFRange()
            return AXValueGetValue(value, .cfRange, &range) ? range : nil
        default:
            return nil
        }
    }

    private static func accessibilityValue(_ value: Any) -> CFTypeRef? {
        if var range = value as? CFRange { return AXValueCreate(.cfRange, &range) }
        if let number = value as? Int { return number as CFNumber }
        if let list = value as? [Any] { return list.map { $0 as AnyObject } as CFArray }
        return value as AnyObject
    }
}
