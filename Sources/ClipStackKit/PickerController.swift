import AppKit

/// Opens and closes the picker and carries out its commands.
final class PickerController {
    let model: PickerModel
    let panel = PickerPanel()
    private let monitor: ClipboardMonitor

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
        panel.isVisible ? close() : show()
    }

    func show() {
        monitor.poll()
        model.reset()
        model.notice = Paster.isAllowed ? nil : "Allow Accessibility access to paste automatically"

        // Locate the cursor before the panel takes the keyboard.
        let anchor = CaretLocator.anchorRect()
        let size = CGSize(
            width: PickerView.width,
            height: PickerView.height(forItemCount: model.store.items.count)
        )
        let screen = NSScreen.screens.first { $0.frame.contains(anchor.origin) } ?? NSScreen.main
        let origin = screen.map {
            PanelPlacement.origin(panelSize: size, anchor: anchor, visibleFrame: $0.visibleFrame)
        } ?? anchor.origin

        panel.setFrame(CGRect(origin: origin, size: size), display: true)
        panel.makeKeyAndOrderFront(nil)
    }

    func close() {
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
