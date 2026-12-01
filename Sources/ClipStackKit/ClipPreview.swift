import AppKit
import ImageIO

/// What a row shows for an image, file, or link entry. Worked out once when the entry
/// is recorded, so drawing a row never decodes a full-size image.
struct ClipPreview {
    var thumbnail: CGImage?
    /// The image's size in pixels, such as "1920 × 1080".
    var dimensions: String?
    var fileIcon: NSImage?
    /// The icon of a link's website.
    var websiteIcon: CGImage?
}

/// Reads a small version of an image, and its size, without keeping the full bitmap.
nonisolated enum ImageThumbnailer {
    struct Output: Sendable {
        let thumbnail: CGImage?
        let pixelSize: CGSize?
    }

    /// Rows are 32 points tall. This leaves room for Retina displays and for images
    /// much wider than they are tall.
    static let maximumPixelSize = 256

    /// Runs off the main actor: decoding a large screenshot takes a while.
    @concurrent
    static func load(from data: Data) async -> Output {
        read(data)
    }

    static func read(_ data: Data, maximumPixelSize: Int = maximumPixelSize) -> Output {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions) else {
            return Output(thumbnail: nil, pixelSize: nil)
        }

        // The size comes from the file's header, with no decoding.
        var pixelSize: CGSize?
        if let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
           let width = properties[kCGImagePropertyPixelWidth] as? Int,
           let height = properties[kCGImagePropertyPixelHeight] as? Int {
            pixelSize = CGSize(width: width, height: height)
        }

        let thumbnailOptions = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maximumPixelSize,
        ] as CFDictionary
        return Output(
            thumbnail: CGImageSourceCreateThumbnailAtIndex(source, 0, thumbnailOptions),
            pixelSize: pixelSize
        )
    }
}
