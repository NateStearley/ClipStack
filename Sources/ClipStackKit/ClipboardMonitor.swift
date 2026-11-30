import AppKit

/// Watches the pasteboard and records new copies. macOS has no change notification,
/// so this polls the change count, which is cheap and doesn't read any content.
public final class ClipboardMonitor {
    private let pasteboard: NSPasteboard
    private let store: HistoryStore
    private var lastChangeCount: Int
    private var timer: Timer?

    public init(pasteboard: NSPasteboard = .general, store: HistoryStore) {
        self.pasteboard = pasteboard
        self.store = store
        lastChangeCount = pasteboard.changeCount
    }

    public func start() {
        guard timer == nil else { return }
        let timer = Timer(timeInterval: 0.3, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
        timer.tolerance = 0.1
        // `.common` keeps recording while a menu is open.
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    /// Records the pasteboard's content if it changed since the last check.
    public func poll() {
        guard pasteboard.changeCount != lastChangeCount else { return }
        lastChangeCount = pasteboard.changeCount

        if #available(macOS 15.4, *), pasteboard.accessBehavior == .alwaysDeny { return }
        if let item = PasteboardCodec.read(from: pasteboard) { store.add(item) }
    }

    /// Puts a history entry on the pasteboard without recording it as a new copy.
    @discardableResult
    public func copyToPasteboard(_ item: ClipItem, asPlainText: Bool = false) -> Bool {
        // Pick up anything copied since the last tick before overwriting it.
        poll()
        guard PasteboardCodec.write(item, to: pasteboard, asPlainText: asPlainText) else {
            return false
        }
        lastChangeCount = pasteboard.changeCount
        store.add(item)
        return true
    }
}
