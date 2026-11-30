import Observation

/// Which entry is highlighted while the picker is open.
@Observable
public final class PickerModel {
    public let store: HistoryStore
    public private(set) var selectedIndex = 0
    /// Shown in the footer when something needs the user's attention.
    public var notice: String?

    public init(store: HistoryStore) {
        self.store = store
    }

    public var selectedItem: ClipItem? { item(at: selectedIndex) }

    public func item(at index: Int) -> ClipItem? {
        store.items.indices.contains(index) ? store.items[index] : nil
    }

    public func reset() {
        selectedIndex = 0
    }

    /// Moves the highlight, stopping at either end of the list.
    public func move(by offset: Int) {
        select(selectedIndex + offset)
    }

    public func select(_ index: Int) {
        selectedIndex = max(0, min(index, store.items.count - 1))
    }

    public func deleteSelected() {
        guard let item = selectedItem else { return }
        store.remove(id: item.id)
        select(selectedIndex)
    }
}
