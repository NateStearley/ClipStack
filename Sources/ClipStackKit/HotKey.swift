import Carbon.HIToolbox

/// A system-wide keyboard shortcut. Uses Carbon's hot key API, which needs no
/// permission and keeps the keystroke from reaching the app in front.
final class HotKey {
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private let action: () -> Void

    /// Fails if the shortcut can't be registered, for example because another app owns it.
    /// The registration lasts for the life of the app, so keep the instance alive.
    init?(keyCode: Int, modifiers: Int, action: @escaping () -> Void) {
        self.action = action

        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let callback: EventHandlerUPP = { _, _, context in
            guard let context else { return OSStatus(eventNotHandledErr) }
            // Carbon delivers hot key events on the main thread.
            MainActor.assumeIsolated {
                Unmanaged<HotKey>.fromOpaque(context).takeUnretainedValue().action()
            }
            return noErr
        }
        let installed = InstallEventHandler(
            GetApplicationEventTarget(), callback, 1, &eventType,
            Unmanaged.passUnretained(self).toOpaque(), &handler
        )
        guard installed == noErr else { return nil }

        let identifier = EventHotKeyID(signature: OSType(0x434C_5053), id: 1)  // "CLPS"
        let registered = RegisterEventHotKey(
            UInt32(keyCode), UInt32(modifiers), identifier,
            GetApplicationEventTarget(), 0, &hotKey
        )
        guard registered == noErr else {
            RemoveEventHandler(handler)
            return nil
        }
    }
}
