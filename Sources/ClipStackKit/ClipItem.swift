import AppKit

/// One entry in the clipboard history.
public nonisolated struct ClipItem: Identifiable, Equatable, Sendable {
    /// What the entry is, used for the preview and for spotting duplicates.
    public enum Kind: Equatable, Sendable {
        case text(String)
        case image(Data)
        case files([URL])
    }

    /// The data for one pasteboard item, keyed by type, so formatting survives a round trip.
    public typealias Representations = [NSPasteboard.PasteboardType: Data]

    public let id: UUID
    public let kind: Kind
    public let contents: [Representations]

    public init(id: UUID = UUID(), kind: Kind, contents: [Representations]) {
        self.id = id
        self.kind = kind
        self.contents = contents
    }

    /// A plain text entry, with no extra formatting.
    public init(text: String) {
        self.init(kind: .text(text), contents: [[.string: Data(text.utf8)]])
    }

    /// How much memory the entry's data takes up.
    public var byteCount: Int {
        contents.reduce(0) { total, representations in
            representations.values.reduce(total) { $0 + $1.count }
        }
    }

    /// The text to paste when the user asks for no formatting. `nil` for images.
    public var plainText: String? {
        switch kind {
        case .text(let text): text
        case .files(let urls): urls.map { $0.path(percentEncoded: false) }.joined(separator: "\n")
        case .image: nil
        }
    }
}
