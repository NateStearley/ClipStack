import ApplicationServices
import Carbon.HIToolbox

/// Presses ⌘V in whichever app has keyboard focus.
enum Paster {
    /// Sending keystrokes to other apps requires the Accessibility permission.
    static var isAllowed: Bool { AXIsProcessTrusted() }

    /// Shows the system dialog that leads to the Accessibility setting.
    static func requestPermission() {
        // The value of `kAXTrustedCheckOptionPrompt`, which Swift 6 can't read safely.
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    static func pressCommandV() {
        let source = CGEventSource(stateID: .combinedSessionState)
        for isDown in [true, false] {
            let event = CGEvent(
                keyboardEventSource: source,
                virtualKey: CGKeyCode(kVK_ANSI_V),
                keyDown: isDown
            )
            // Set exactly ⌘, even if the user is still holding Shift.
            event?.flags = .maskCommand
            event?.post(tap: .cghidEventTap)
        }
    }
}
