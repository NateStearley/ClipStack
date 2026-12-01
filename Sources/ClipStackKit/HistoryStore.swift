import AppKit
import Observation

/// The clipboard history, newest first. Kept in memory only: nothing is written to disk.
@Observable
public final class HistoryStore {
    public private(set) var items: [ClipItem] = []
    /// Thumbnails and icons for the rows, by entry. Images get theirs a moment after
    /// they are added.
    private(set) var previews: [ClipItem.ID: ClipPreview] = [:]
    public let limit: Int
    /// The most memory the entries may use together. The newest entry is always kept.
    public let byteLimit: Int

    /// Fetches icons for links. While `nil`, the history makes no network requests.
    var favicons: FaviconLoader? {
        didSet {
            if favicons == nil {
                for item in items where item.linkURL != nil { previews[item.id] = nil }
            } else {
                items.forEach(preparePreview)
            }
        }
    }

    public init(limit: Int = 25, byteLimit: Int = 100 * 1024 * 1024) {
        precondition(limit > 0, "A history needs room for at least one item")
        self.limit = limit
        self.byteLimit = byteLimit
    }

    /// Puts `item` at the top. Copying something already in the history moves it up.
    public func add(_ item: ClipItem) {
        items.removeAll { $0.kind == item.kind }
        items.insert(item, at: 0)
        if items.count > limit { items.removeLast(items.count - limit) }

        var byteCount = items.reduce(0) { $0 + $1.byteCount }
        while byteCount > byteLimit, items.count > 1 {
            byteCount -= items.removeLast().byteCount
        }

        discardUnusedPreviews()
        preparePreview(for: item)
    }

    public func remove(id: ClipItem.ID) {
        items.removeAll { $0.id == id }
        previews[id] = nil
    }

    public func clear() {
        items.removeAll()
        previews.removeAll()
    }

    private func discardUnusedPreviews() {
        guard !previews.isEmpty else { return }
        let kept = Set(items.map(\.id))
        for id in previews.keys where !kept.contains(id) { previews[id] = nil }
    }

    private func preparePreview(for item: ClipItem) {
        guard previews[item.id] == nil else { return }
        switch item.kind {
        case .text:
            guard let favicons, let link = item.linkURL else { return }
            // A site seen before needs no request, and no wait.
            if let icon = favicons.rememberedIcon(for: link) {
                previews[item.id] = ClipPreview(websiteIcon: icon)
                return
            }
            let id = item.id
            Task { [weak self] in
                let icon = await favicons.icon(for: link)
                // The entry may be gone, or icons switched off, by the time it arrives.
                guard let self, let icon, self.favicons != nil,
                      items.contains(where: { $0.id == id }) else { return }
                previews[id] = ClipPreview(websiteIcon: icon)
            }
        case .files(let urls):
            guard let path = urls.first?.path(percentEncoded: false) else { return }
            previews[item.id] = ClipPreview(fileIcon: NSWorkspace.shared.icon(forFile: path))
        case .image(let data):
            let id = item.id
            Task { [weak self] in
                let output = await ImageThumbnailer.load(from: data)
                // The entry may have been removed while the image was being read.
                guard let self, items.contains(where: { $0.id == id }) else { return }
                previews[id] = ClipPreview(
                    thumbnail: output.thumbnail,
                    dimensions: output.pixelSize.map { "\(Int($0.width)) × \(Int($0.height))" }
                )
            }
        }
    }
}
