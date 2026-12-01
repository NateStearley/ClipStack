import CoreFoundation
import CoreGraphics
import Testing
@testable import ClipStackKit

/// A stand-in for an element of another app, supporting only what a test gives it.
private final class FakeNode: AccessibilityNode {
    var values: [String: Any]
    var answers: [String: (Any) -> Any?]

    init(_ values: [String: Any] = [:], answers: [String: (Any) -> Any?] = [:]) {
        self.values = values
        self.answers = answers
    }

    func value(_ attribute: String) -> Any? { values[attribute] }
    func value(_ attribute: String, for parameter: Any) -> Any? { answers[attribute]?(parameter) }
}

private func element(_ role: String, _ frame: CGRect, _ extra: [String: Any] = [:]) -> [String: Any] {
    var values: [String: Any] = ["AXRole": role, "AXPosition": frame.origin, "AXSize": frame.size]
    values.merge(extra) { _, new in new }
    return values
}

struct CursorFinderTests {
    private let finder = CursorFinder<FakeNode>()
    private let windowFrame = CGRect(x: 0, y: 0, width: 1200, height: 800)
    private let editorFrame = CGRect(x: 100, y: 100, width: 800, height: 600)
    private let caret = CGRect(x: 300, y: 250, width: 1, height: 18)

    private var window: FakeNode { FakeNode(element("AXWindow", windowFrame)) }

    /// An editor with a selection but no way to measure it.
    private func silentEditor(frame: CGRect? = nil) -> FakeNode {
        FakeNode(element(
            "AXTextArea", frame ?? editorFrame,
            ["AXSelectedTextRange": CFRange(location: 5, length: 0)]
        ))
    }

    private func find(_ focused: FakeNode?, click: CGPoint? = nil) -> CursorFinder<FakeNode>.Result {
        finder.find(focused: focused, window: window, lastClick: click)
    }

    @Test func readsAWebCursorFromTextMarkers() {
        let editor = FakeNode(
            element("AXTextArea", editorFrame, ["AXSelectedTextMarkerRange": "selection"]),
            answers: ["AXBoundsForTextMarkerRange": { _ in self.caret }]
        )
        #expect(find(editor).anchor == .text(caret))
        #expect(find(editor).method == "text marker")
    }

    @Test func measuresTheCharacterBeforeAnEmptyMarker() {
        let character = CGRect(x: 290, y: 250, width: 10, height: 18)
        let editor = FakeNode(
            element("AXTextArea", editorFrame, ["AXSelectedTextMarkerRange": "selection"]),
            answers: [
                "AXBoundsForTextMarkerRange": { range in
                    range as? String == "character" ? character : CGRect.zero
                },
                "AXStartTextMarkerForTextMarkerRange": { _ in "start" },
                "AXPreviousTextMarkerForTextMarker": { _ in "previous" },
                "AXTextMarkerRangeForUnorderedTextMarkers": { _ in "character" },
            ]
        )
        #expect(find(editor).anchor == .text(CGRect(x: 300, y: 250, width: 0, height: 18)))
    }

    @Test func measuresTheCharacterBeforeAnEmptyRange() {
        let editor = silentEditor()
        editor.answers["AXBoundsForRange"] = { parameter in
            let range = parameter as! CFRange
            return range.length == 0 ? CGRect.zero : CGRect(x: 290, y: 250, width: 10, height: 18)
        }
        #expect(find(editor).anchor == .text(CGRect(x: 300, y: 250, width: 0, height: 18)))
    }

    @Test func fallsBackToTheCursorLine() {
        let editor = silentEditor()
        editor.values["AXInsertionPointLineNumber"] = 3
        editor.answers["AXRangeForLine"] = { _ in CFRange(location: 40, length: 20) }
        editor.answers["AXBoundsForRange"] = { parameter in
            (parameter as! CFRange).location == 40
                ? CGRect(x: 110, y: 400, width: 200, height: 18) : nil
        }
        #expect(find(editor).method == "cursor line")
        #expect(find(editor).anchor == .text(CGRect(x: 110, y: 400, width: 0, height: 18)))
    }

    @Test func looksInsideAContainerForTheFocusedText() {
        let editor = silentEditor()
        editor.values["AXFocused"] = true
        editor.answers["AXBoundsForRange"] = { _ in self.caret }
        let group = FakeNode(element("AXGroup", windowFrame, [
            "AXChildren": [FakeNode(element("AXButton", .zero)), FakeNode(["AXChildren": [editor]])],
        ]))
        #expect(find(group).anchor == .text(caret))
    }

    @Test func asksTheParentWhenTheElementIsSilent() {
        let page = FakeNode(
            element("AXWebArea", windowFrame, ["AXSelectedTextMarkerRange": "selection"]),
            answers: ["AXBoundsForTextMarkerRange": { _ in self.caret }]
        )
        let editor = silentEditor()
        editor.values["AXParent"] = page
        #expect(find(editor).anchor == .text(caret))
        #expect(find(editor).method == "text marker, from a parent")
    }

    @Test func aShortFieldBeatsTheLastClick() {
        let frame = CGRect(x: 100, y: 100, width: 300, height: 24)
        let result = find(silentEditor(frame: frame), click: CGPoint(x: 150, y: 110))
        #expect(result.anchor == .text(frame))
        #expect(result.missingCursor?.contains("AXTextArea") == true)
    }

    @Test func usesTheLastClickInsideALargeEditor() {
        let result = find(silentEditor(), click: CGPoint(x: 400, y: 300))
        #expect(result.method == "last click")
        #expect(result.anchor == .text(CGRect(x: 400, y: 290, width: 0, height: 20)))
    }

    @Test func ignoresAClickOutsideWhatIsBeingTypedIn() {
        let result = find(silentEditor(), click: CGPoint(x: 1100, y: 50))
        #expect(result.anchor == .area(editorFrame))
    }

    @Test func usesTheClickWhenOnlyTheWindowIsKnown() {
        let result = find(nil, click: CGPoint(x: 600, y: 500))
        #expect(result.method == "last click")
    }

    @Test func endsAtTheWindowThenAtNothing() {
        #expect(find(nil).anchor == .area(windowFrame))
        let nothing = finder.find(focused: nil, window: nil, lastClick: CGPoint(x: 5, y: 5))
        #expect(nothing.anchor == .unknown)
    }

    @Test func skipsRectanglesThatAreOffScreen() {
        var finder = CursorFinder<FakeNode>()
        finder.isOnScreen = { $0.minX < 1000 }
        let editor = silentEditor()
        editor.answers["AXBoundsForRange"] = { _ in CGRect(x: 5000, y: 250, width: 0, height: 18) }
        let result = finder.find(focused: editor, window: window, lastClick: nil)
        #expect(result.anchor == .area(editorFrame))
    }

    @Test func survivesAnElementTreeThatLoops() {
        let loop = FakeNode(element("AXGroup", windowFrame))
        loop.values["AXChildren"] = [loop, loop]
        loop.values["AXParent"] = loop
        #expect(find(loop).anchor == .area(windowFrame))
    }

    // MARK: - Implausible answers

    @Test(arguments: [
        // The whole element instead of the cursor.
        CGRect(x: 100, y: 100, width: 800, height: 600),
        // Far too wide to be a cursor.
        CGRect(x: 200, y: 250, width: 500, height: 18),
        // Empty, at the corner of the display.
        CGRect(x: 0, y: 0, width: 0, height: 18),
    ])
    func rejectsAnImplausibleCursor(rect: CGRect) {
        let editor = silentEditor()
        editor.answers["AXBoundsForRange"] = { parameter in
            (parameter as! CFRange).length == 0 ? rect : nil
        }
        #expect(find(editor).anchor == .area(editorFrame))
    }

    @Test func aLineBreakBeforeTheCursorIsNotMeasured() {
        let editor = silentEditor()
        editor.answers["AXBoundsForRange"] = { parameter in
            switch ((parameter as! CFRange).location, (parameter as! CFRange).length) {
            // The line break stretches to the edge of the editor.
            case (4, 1): CGRect(x: 300, y: 230, width: 600, height: 18)
            case (5, 1): CGRect(x: 110, y: 250, width: 9, height: 18)
            default: nil
            }
        }
        #expect(find(editor).anchor == .text(CGRect(x: 110, y: 250, width: 0, height: 18)))
    }

    // MARK: - Deeper search

    @Test func followsTheNamedFocusedElement() {
        let editor = silentEditor()
        editor.answers["AXBoundsForRange"] = { _ in self.caret }
        let page = FakeNode(element("AXWebArea", windowFrame, ["AXFocusedUIElement": editor]))
        #expect(find(page).anchor == .text(caret))
    }

    @Test func triesANestedEditorWhenTheOuterOneCannotBeMeasured() {
        let inner = silentEditor()
        inner.values["AXFocused"] = true
        inner.answers["AXBoundsForRange"] = { _ in self.caret }
        let outer = silentEditor()
        outer.values["AXChildren"] = [inner]
        #expect(find(outer).anchor == .text(caret))
        #expect(find(outer).method == "text range, from a child")
    }

    // MARK: - Nearby text

    /// An editor that knows the cursor's character position, holding two lines of text.
    private func editorWithLines(cursorAt location: Int, total: Int = 21) -> FakeNode {
        func line(_ y: CGFloat) -> FakeNode {
            FakeNode(element(
                "AXStaticText", CGRect(x: 120, y: y, width: 100, height: 20),
                ["AXNumberOfCharacters": 10]
            ))
        }
        return FakeNode(element("AXTextArea", editorFrame, [
            "AXSelectedTextRange": CFRange(location: location, length: 0),
            "AXNumberOfCharacters": total,
            "AXChildren": [line(200), FakeNode(["AXChildren": [line(220)]])],
        ]))
    }

    @Test func estimatesFromTheLineHoldingTheCursor() {
        // Ten characters and a line break, then half way along the second line.
        let result = find(editorWithLines(cursorAt: 16))
        #expect(result.method == "nearby text")
        #expect(result.anchor == .text(CGRect(x: 170, y: 220, width: 0, height: 20)))
    }

    @Test func doesNotEstimateWhenTheTextDoesNotAddUp() {
        #expect(find(editorWithLines(cursorAt: 16, total: 90)).anchor == .area(editorFrame))
    }

    @Test func saysHowPreciseEachAnswerIs() {
        let exact = silentEditor()
        exact.answers["AXBoundsForRange"] = { _ in self.caret }
        #expect(find(exact).precision == .exact)
        #expect(find(editorWithLines(cursorAt: 3)).precision == .close)
        #expect(find(silentEditor()).precision == .rough)
        #expect(find(nil).precision == .rough)
    }
}

struct RetryTests {
    private func run(
        settlingOn target: Int, budget: Duration = .seconds(5)
    ) async -> (result: Int, attempts: Int) {
        var count = 0
        return await retrying(
            after: [.milliseconds(1), .milliseconds(1), .milliseconds(1)],
            budget: budget,
            sleep: { _ in },
            attempt: { count += 1; return count },
            isSettled: { $0 >= target }
        )
    }

    @Test func stopsAsSoonAsTheAnswerIsGood() async {
        #expect(await run(settlingOn: 1).attempts == 1)
        #expect(await run(settlingOn: 3).attempts == 3)
    }

    @Test func givesUpAfterTheLastPause() async {
        #expect(await run(settlingOn: 100).attempts == 4)
    }

    @Test func staysWithinItsTimeBudget() async {
        #expect(await run(settlingOn: 100, budget: .zero).attempts == 1)
    }
}
