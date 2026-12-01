import CoreFoundation
import CoreGraphics

/// One element of another app's interface, as the Accessibility API describes it.
///
/// Values arrive as Swift types (`String`, `Bool`, `Int`, `CGRect`, `CGPoint`, `CGSize`,
/// `CFRange`, nodes and arrays of nodes). Anything else, such as a text marker, is passed
/// through untouched so it can be handed back as a parameter.
protocol AccessibilityNode {
    func value(_ attribute: String) -> Any?
    /// A value that depends on a parameter, such as the bounds of some text.
    func value(_ attribute: String, for parameter: Any) -> Any?
    /// Several values at once, in the order asked. Each request to another app is a
    /// round trip, so asking together is quicker than asking one at a time.
    func read(_ attributes: [String]) -> [Any?]
}

extension AccessibilityNode {
    func read(_ attributes: [String]) -> [Any?] {
        attributes.map(value)
    }
}

/// Finds where the user is typing. Apps support very different parts of the
/// Accessibility API, so this tries one method after another, most precise first.
///
/// Every rectangle and point here uses Accessibility coordinates.
struct CursorFinder<Node: AccessibilityNode> {
    /// How closely a result pins down the cursor.
    enum Precision {
        /// Reported by the app.
        case exact
        /// Worked out from nearby text, or a field small enough that it hardly matters.
        case close
        /// Only the general area. Worth asking again in case the app wasn't ready.
        case rough
    }

    struct Result {
        let anchor: PickerAnchor
        /// Which method worked, for the log.
        let method: String
        var precision = Precision.rough
        /// What the focused element offered, when its cursor couldn't be read.
        var missingCursor: String?
    }

    /// Rejects rectangles that are off every display.
    var isOnScreen: (CGRect) -> Bool = { _ in true }

    /// A text field no taller than this is as good as the cursor itself.
    private let shortFieldHeight: CGFloat = 120
    private let searchLimit = 1_500
    /// Keeps a huge or slow element tree from delaying the picker.
    var searchTimeLimit = Duration.milliseconds(120)
    /// A single character wider than this is really a line break or a whole line.
    private let widestCharacter: CGFloat = 80

    /// - Parameters:
    ///   - focused: The element with keyboard focus, if the app reports one.
    ///   - window: The app's focused window.
    ///   - lastClick: Where the user last clicked, which is usually where they put the cursor.
    func find(focused: Node?, window: Node?, lastClick: CGPoint?) -> Result {
        // The window comes first: it is the fallback if the app stops answering during
        // the longer search below.
        let windowFrame = window.flatMap(frame).flatMap { isOnScreen($0) ? $0 : nil }
        let element = (focused ?? window).map { textElement(under: $0) ?? $0 }
        let elementFrame = element.flatMap(frame)
        var missingCursor: String?

        if let element {
            // 1. The cursor itself, asked of the element and then of what contains it.
            var node: Node? = element
            for level in 0..<4 {
                guard let current = node else { break }
                if let (rect, method) = cursor(in: current, within: elementFrame) {
                    let source = level == 0 ? method : "\(method), from a parent"
                    return Result(anchor: .text(rect), method: source, precision: .exact)
                }
                node = current.value("AXParent") as? Node
            }

            // 2. Browsers can nest the real editor inside the element that has focus.
            if let inner = focusedDescendant(of: element),
               let (rect, method) = cursor(in: inner, within: frame(inner)) {
                return Result(
                    anchor: .text(rect), method: "\(method), from a child", precision: .exact
                )
            }
            missingCursor = describe(element, frame: elementFrame)

            // 3. The position within the text is known, just not where that is on screen.
            if let rect = estimatedCursor(in: element, within: elementFrame) {
                return Result(
                    anchor: .text(rect), method: "nearby text", precision: .close,
                    missingCursor: missingCursor
                )
            }
        }

        let field = element.flatMap { isTextInput($0) ? elementFrame : nil }
            .flatMap { $0.width >= 1 && $0.height >= 1 && isOnScreen($0) ? $0 : nil }

        // 4. A short text field pins the cursor down well enough.
        if let field, field.height <= shortFieldHeight {
            return Result(
                anchor: .text(field), method: "text field", precision: .close,
                missingCursor: missingCursor
            )
        }

        // 5. Where the user clicked, if that is inside what they're typing in.
        if let lastClick, let container = field ?? windowFrame ?? elementFrame,
           container.contains(lastClick) {
            let line = CGRect(x: lastClick.x, y: lastClick.y - 10, width: 0, height: 20)
            return Result(anchor: .text(line), method: "last click", missingCursor: missingCursor)
        }

        // 6. Somewhere in the text area or window.
        if let field {
            return Result(anchor: .area(field), method: "text area", missingCursor: missingCursor)
        }
        if let windowFrame {
            return Result(anchor: .area(windowFrame), method: "window", missingCursor: missingCursor)
        }
        return Result(anchor: .unknown, method: "nothing reported", missingCursor: missingCursor)
    }

    // MARK: - Finding the element being typed in

    /// Some apps report a container as focused. This looks inside it for the focused text.
    private func textElement(under root: Node) -> Node? {
        if isFocusableText(root) { return root }

        // Containers often name their focused element, which is quicker than searching.
        var node = root
        for _ in 0..<10 {
            guard let inner = node.value("AXFocusedUIElement") as? Node else { break }
            if isFocusableText(inner) { return inner }
            node = inner
        }
        return focusedDescendant(of: root)
    }

    /// Searches breadth first for text with focus, below `root`.
    private func focusedDescendant(of root: Node) -> Node? {
        let clock = ContinuousClock()
        let deadline = clock.now + searchTimeLimit
        var queue = root.value("AXChildren") as? [Node] ?? []
        var next = 0
        while next < queue.count, next < searchLimit, clock.now < deadline {
            let node = queue[next]
            next += 1
            let values = node.read(["AXFocused", "AXChildren"])
            if values[0] as? Bool == true, isFocusableText(node) { return node }
            let room = max(0, searchLimit - queue.count)
            queue.append(contentsOf: (values[1] as? [Node] ?? []).prefix(room))
        }
        return nil
    }

    private func isFocusableText(_ node: Node) -> Bool {
        hasSelection(node) && !isWebPage(node)
    }

    private func hasSelection(_ node: Node) -> Bool {
        node.value("AXSelectedTextRange") != nil || node.value("AXSelectedTextMarkerRange") != nil
    }

    private func isWebPage(_ node: Node) -> Bool {
        node.value("AXRole") as? String == "AXWebArea"
    }

    private func isTextInput(_ node: Node) -> Bool {
        let textRoles = ["AXTextField", "AXTextArea", "AXComboBox"]
        if let role = node.value("AXRole") as? String, textRoles.contains(role) { return true }
        // Custom editors may use other roles but still have a text selection.
        return node.value("AXSelectedTextRange") != nil && !isWebPage(node)
    }

    // MARK: - Reading the cursor

    private func cursor(in node: Node, within field: CGRect?) -> (CGRect, String)? {
        let selection = node.value("AXSelectedTextRange") as? CFRange
        let nothingSelected = selection?.length == 0
        // Web pages describe text with markers; native apps with character ranges.
        // The flag says whether the answer should be as thin as a cursor.
        let methods: [(String, Bool, (Node) -> CGRect?)] = [
            ("text marker", nothingSelected, markerCursor),
            ("character before marker", true, markerNeighbour),
            ("text range", nothingSelected, rangeCursor),
            ("neighbouring character", true, rangeNeighbour),
            ("cursor line", true, lineCursor),
        ]
        for (name, isCursor, method) in methods {
            if let rect = method(node), isBelievable(rect, within: field, isCursor: isCursor) {
                return (rect, name)
            }
        }
        return nil
    }

    private func isBelievable(_ rect: CGRect, within field: CGRect?, isCursor: Bool) -> Bool {
        PanelPlacement.isPlausibleCursor(rect, inElement: field, isCursor: isCursor)
            && isOnScreen(rect.insetBy(dx: -1, dy: 0))
    }

    private func markerCursor(_ node: Node) -> CGRect? {
        guard let range = node.value("AXSelectedTextMarkerRange") else { return nil }
        return node.value("AXBoundsForTextMarkerRange", for: range) as? CGRect
    }

    private func markerNeighbour(_ node: Node) -> CGRect? {
        guard let selection = node.value("AXSelectedTextMarkerRange"),
              let start = node.value("AXStartTextMarkerForTextMarkerRange", for: selection),
              let previous = node.value("AXPreviousTextMarkerForTextMarker", for: start),
              let character = node.value(
                  "AXTextMarkerRangeForUnorderedTextMarkers", for: [previous, start]
              ),
              let rect = node.value("AXBoundsForTextMarkerRange", for: character) as? CGRect,
              isCharacter(rect) else { return nil }
        return CGRect(x: rect.maxX, y: rect.minY, width: 0, height: rect.height)
    }

    private func rangeCursor(_ node: Node) -> CGRect? {
        guard let selection = node.value("AXSelectedTextRange") as? CFRange else { return nil }
        return bounds(of: selection, in: node)
    }

    /// Many apps give no size for an empty selection, so measure a neighbouring
    /// character: the right edge of the one before, or the left edge of the one after.
    private func rangeNeighbour(_ node: Node) -> CGRect? {
        guard let selection = node.value("AXSelectedTextRange") as? CFRange else { return nil }
        return edge(at: selection.location, in: node)
    }

    private func edge(at location: Int, in node: Node) -> CGRect? {
        if location > 0 {
            let previous = CFRange(location: location - 1, length: 1)
            if let rect = bounds(of: previous, in: node), isCharacter(rect) {
                return CGRect(x: rect.maxX, y: rect.minY, width: 0, height: rect.height)
            }
        }
        let following = CFRange(location: location, length: 1)
        guard let rect = bounds(of: following, in: node), isCharacter(rect) else { return nil }
        return CGRect(x: rect.minX, y: rect.minY, width: 0, height: rect.height)
    }

    private func isCharacter(_ rect: CGRect) -> Bool {
        rect.height > 0 && rect.width <= widestCharacter
    }

    /// The start of the line holding the cursor: right height, approximate position across.
    private func lineCursor(_ node: Node) -> CGRect? {
        guard let line = node.value("AXInsertionPointLineNumber") as? Int,
              let range = node.value("AXRangeForLine", for: line) as? CFRange,
              let rect = bounds(of: range, in: node), rect.height > 0 else { return nil }
        return CGRect(x: rect.minX, y: rect.minY, width: 0, height: rect.height)
    }

    // MARK: - Estimating from nearby text

    /// Some web editors say which character the cursor is at but not where it is. The
    /// pieces of text inside the editor do have positions, so find the one holding it.
    private func estimatedCursor(in node: Node, within field: CGRect?) -> CGRect? {
        guard let selection = node.value("AXSelectedTextRange") as? CFRange,
              selection.location >= 0,
              let total = node.value("AXNumberOfCharacters") as? Int else { return nil }

        let runs = textRuns(under: node)
        let covered = runs.reduce(0) { $0 + $1.length }
        // Only trust the count if the pieces account for the whole text, either exactly
        // or with one line break between each. Otherwise the position would drift.
        let lineBreak: Int
        if runs.isEmpty {
            return nil
        } else if total == covered {
            lineBreak = 0
        } else if total == covered + runs.count - 1 {
            lineBreak = 1
        } else {
            return nil
        }

        var offset = selection.location
        for run in runs {
            guard offset <= run.length else {
                offset -= run.length + lineBreak
                continue
            }
            if let rect = edge(at: offset, in: run.node),
               isBelievable(rect, within: field, isCursor: true) {
                return rect
            }
            // A single line of text: assume its characters are evenly spaced.
            guard run.length > 0, let line = frame(run.node), line.height <= 40 else { return nil }
            let x = line.minX + line.width * CGFloat(max(0, offset)) / CGFloat(run.length)
            let rect = CGRect(x: x, y: line.minY, width: 0, height: line.height)
            return isBelievable(rect, within: field, isCursor: true) ? rect : nil
        }
        return nil
    }

    /// The pieces of text inside `root`, in reading order, with their lengths.
    private func textRuns(under root: Node) -> [(node: Node, length: Int)] {
        let clock = ContinuousClock()
        let deadline = clock.now + searchTimeLimit
        var runs: [(node: Node, length: Int)] = []
        var stack = Array((root.value("AXChildren") as? [Node] ?? []).reversed())
        var visited = 0
        while let node = stack.popLast() {
            visited += 1
            // A partial list would give a wrong answer, so give up instead.
            guard visited <= searchLimit, clock.now < deadline else { return [] }
            if node.value("AXRole") as? String == "AXStaticText" {
                // Only the length is used; the text itself is never kept.
                let length = node.value("AXNumberOfCharacters") as? Int
                    ?? (node.value("AXValue") as? String)?.utf16.count
                if let length { runs.append((node, length)) }
            } else {
                stack.append(contentsOf: (node.value("AXChildren") as? [Node] ?? []).reversed())
            }
        }
        return runs
    }

    private func bounds(of range: CFRange, in node: Node) -> CGRect? {
        node.value("AXBoundsForRange", for: range) as? CGRect
    }

    // MARK: - Describing elements

    private func frame(_ node: Node) -> CGRect? {
        guard let position = node.value("AXPosition") as? CGPoint,
              let size = node.value("AXSize") as? CGSize else { return nil }
        return CGRect(origin: position, size: size)
    }

    /// The element's type, size, and attribute support. Never its content.
    private func describe(_ node: Node, frame: CGRect?) -> String {
        let role = node.value("AXRole") as? String ?? "none"
        let size = frame.map { "\(Int($0.width))x\(Int($0.height))" } ?? "unknown"
        let markers = node.value("AXSelectedTextMarkerRange") != nil
        let range = node.value("AXSelectedTextRange") != nil
        return "role \(role), size \(size), markers \(markers), range \(range)"
    }
}
