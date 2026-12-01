import AppKit
import Testing
@testable import ClipStackKit

private func pngData(width: Int, height: Int) throws -> Data {
    let bitmap = try #require(NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    ))
    return try #require(bitmap.representation(using: .png, properties: [:]))
}

struct MemoryLimitTests {
    @Test func aTIFFBesideAPNGIsNotKept() throws {
        let pasteboard = NSPasteboard.withUniqueName()
        pasteboard.clearContents()
        let item = NSPasteboardItem()
        item.setData(Data([1, 2, 3]), forType: .png)
        item.setData(Data(repeating: 0, count: 100), forType: .tiff)
        pasteboard.writeObjects([item])

        let clip = try #require(PasteboardCodec.read(from: pasteboard, maximumByteCount: 50))
        #expect(clip.contents.first?[.png] == Data([1, 2, 3]))
        #expect(clip.contents.first?[.tiff] == nil)
        #expect(clip.byteCount == 3)
    }

    @Test func aTIFFOnItsOwnIsKept() throws {
        let pasteboard = NSPasteboard.withUniqueName()
        pasteboard.clearContents()
        pasteboard.setData(Data([4, 5, 6]), forType: .tiff)

        let clip = try #require(PasteboardCodec.read(from: pasteboard))
        #expect(clip.kind == .image(Data([4, 5, 6])))
    }

    @Test func oldestEntriesGoWhenTheHistoryIsTooBig() {
        let store = HistoryStore(limit: 10, byteLimit: 10)
        store.add(ClipItem(text: "aaaa"))
        store.add(ClipItem(text: "bbbb"))
        #expect(store.items.count == 2)

        store.add(ClipItem(text: "cccc"))
        #expect(store.items.map(\.plainText) == ["cccc", "bbbb"])
    }

    @Test func theNewestEntryIsKeptEvenIfTooBig() {
        let store = HistoryStore(limit: 10, byteLimit: 10)
        store.add(ClipItem(text: "small"))
        store.add(ClipItem(text: "much longer than the limit"))
        #expect(store.items.map(\.plainText) == ["much longer than the limit"])
    }
}

struct PreviewTests {
    @Test func thumbnailsAreSmallAndReportTheFullSize() throws {
        let output = ImageThumbnailer.read(try pngData(width: 1000, height: 500))
        #expect(output.pixelSize == CGSize(width: 1000, height: 500))
        let thumbnail = try #require(output.thumbnail)
        #expect(thumbnail.width == ImageThumbnailer.maximumPixelSize)
        #expect(thumbnail.height == ImageThumbnailer.maximumPixelSize / 2)
    }

    @Test func dataThatIsNotAnImageHasNoThumbnail() {
        let output = ImageThumbnailer.read(Data([1, 2, 3]))
        #expect(output.thumbnail == nil)
        #expect(output.pixelSize == nil)
    }

    @Test func anImagesPreviewArrivesAndLeavesWithIt() async throws {
        let store = HistoryStore()
        let data = try pngData(width: 40, height: 20)
        let clip = ClipItem(kind: .image(data), contents: [[.png: data]])
        store.add(clip)

        for _ in 0..<200 where store.previews[clip.id] == nil {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(store.previews[clip.id]?.thumbnail != nil)
        #expect(store.previews[clip.id]?.dimensions == "40 × 20")

        store.remove(id: clip.id)
        #expect(store.previews.isEmpty)
    }
}
