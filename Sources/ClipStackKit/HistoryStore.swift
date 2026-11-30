import Observation

/// The clipboard history, newest first. Kept in memory only: nothing is written to disk.
@Observable
public final class HistoryStore {
    public private(set) var items: [ClipItem] = []
    public let limit: Int

    public init(limit: Int = 25) {
        precondition(limit > 0, "A history needs room for at least one item")
        self.limit = limit
    }

    /// Puts `item` at the top. Copying something already in the history moves it up.
    public func add(_ item: ClipItem) {
        items.removeAll { $0.kind == item.kind }
        items.insert(item, at: 0)
        if items.count > limit { items.removeLast(items.count - limit) }
    }

    public func remove(id: ClipItem.ID) {
        items.removeAll { $0.id == id }
    }

    public func clear() {
        items.removeAll()
    }
}
