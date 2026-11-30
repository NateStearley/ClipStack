import AppKit
import Carbon.HIToolbox

/// Something the user asked the picker to do from the keyboard.
public nonisolated enum PickerCommand: Equatable, Sendable {
    case moveUp
    case moveDown
    case moveToTop
    case moveToBottom
    case paste(asPlainText: Bool)
    case pasteEntry(Int)
    case delete
    case close

    public init?(keyCode: Int, modifiers: NSEvent.ModifierFlags) {
        let command = modifiers.contains(.command)
        switch keyCode {
        case kVK_UpArrow: self = command ? .moveToTop : .moveUp
        case kVK_DownArrow: self = command ? .moveToBottom : .moveDown
        case kVK_Return, kVK_ANSI_KeypadEnter:
            self = .paste(asPlainText: modifiers.contains(.shift))
        case kVK_Escape: self = .close
        case kVK_Delete, kVK_ForwardDelete: self = .delete
        default:
            // ⌘1 … ⌘9 paste that entry directly.
            let digits = [
                kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5,
                kVK_ANSI_6, kVK_ANSI_7, kVK_ANSI_8, kVK_ANSI_9,
            ]
            guard command, let index = digits.firstIndex(of: keyCode) else { return nil }
            self = .pasteEntry(index)
        }
    }
}
