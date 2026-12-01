import AppKit

/// Opens and closes the picker and carries out its commands.
final class PickerController {
    let model: PickerModel
    let panel = PickerPanel()
    private let monitor: ClipboardMonitor
    /// Set while the cursor is being located, before the panel appears.
    private var opening: Task<Void, Never>?

    init(store: HistoryStore, monitor: ClipboardMonitor) {
        model = PickerModel(store: store)
        self.monitor = monitor

        panel.setRootView(PickerView(
            model: model,
            onPaste: { [weak self] index in self?.perform(.pasteEntry(index)) },
            onClear: { store.clear() }
        ))
        panel.onCommand = { [weak self] command in self?.perform(command) }
        panel.onDismiss = { [weak self] in self?.close() }
    }

    func toggle() {
        panel.isVisible || opening != nil ? close() : show()
    }

    /// Locates the cursor, then opens the picker there.
    func show() {
        opening?.cancel()
        opening = Task { [weak self] in
            // The cursor is located before the panel takes the keyboard.
            let anchor = await CaretLocator.anchor()
            guard !Task.isCancelled, let self else { return }
            opening = nil
            present(at: anchor)
        }
    }

    private func present(at anchor: PickerAnchor) {
        monitor.poll()
        model.reset()
        model.notice = Paster.isAllowed ? nil : "Allow Accessibility to paste and find your cursor"

        let size = CGSize(
            width: PickerMetrics.width,
            height: PickerMetrics.height(forItemCount: model.store.items.count)
        )
        let origin = screen(for: anchor).map {
            PanelPlacement.origin(panelSize: size, anchor: anchor, visibleFrame: $0.visibleFrame)
        } ?? .zero

        panel.setFrame(CGRect(origin: origin, size: size), display: true)
        panel.makeKeyAndOrderFront(nil)
        // The shadow follows the rounded shape, which depends on the new size.
        panel.invalidateShadow()
    }

    /// The screen holding the anchor, or the one with the active window.
    private func screen(for anchor: PickerAnchor) -> NSScreen? {
        switch anchor {
        case .text(let rect), .area(let rect):
            let middle = CGPoint(x: rect.midX, y: rect.midY)
            return NSScreen.screens.first { $0.frame.contains(middle) } ?? NSScreen.main
        case .unknown:
            return NSScreen.main
        }
    }

    func close() {
        opening?.cancel()
        opening = nil
        guard panel.isVisible else { return }
        panel.orderOut(nil)
    }

    func perform(_ command: PickerCommand) {
        switch command {
        case .moveUp: model.move(by: -1)
        case .moveDown: model.move(by: 1)
        case .moveToTop: model.select(0)
        case .moveToBottom: model.select(model.store.items.count - 1)
        case .delete: model.deleteSelected()
        case .close: close()
        case .paste(let asPlainText):
            if let item = model.selectedItem { paste(item, asPlainText: asPlainText) }
        case .pasteEntry(let index):
            if let item = model.item(at: index) { paste(item, asPlainText: false) }
        }
    }

    private func paste(_ item: ClipItem, asPlainText: Bool) {
        guard monitor.copyToPasteboard(item, asPlainText: asPlainText) else { return }
        close()

        guard Paster.isAllowed else {
            // The entry is on the clipboard, so ⌘V still works.
            Paster.requestPermission()
            return
        }
        Task {
            // Give keyboard focus a moment to return to the other app.
            try? await Task.sleep(for: .milliseconds(80))
            Paster.pressCommandV()
        }
    }
}
