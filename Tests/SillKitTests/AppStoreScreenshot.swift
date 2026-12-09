import AppKit
import SwiftUI
import Testing
@testable import SillKit

/// Draws the App Store screenshot: Sill's real picker, with real entries, open over a
/// notes app. Skipped unless asked for:
///
///     SILL_SCREENSHOT=dist/Screenshot.png swift test --filter AppStoreScreenshot
///
/// Fetches website icons from the internet.
@Suite struct AppStoreScreenshot {
    nonisolated static let output = ProcessInfo.processInfo.environment["SILL_SCREENSHOT"]
    /// Apple's largest Mac size, 2880 × 1800 pixels, drawn at 2×.
    static let size = CGSize(width: 1440, height: 900)

    @Test(.enabled(if: output != nil), .timeLimit(.minutes(1)))
    func render() async throws {
        let output = URL(filePath: try #require(Self.output))
        let store = try await Self.history()
        let model = PickerModel(store: store)

        // The notes window, and where its text cursor ends up.
        let scene = NSHostingView(rootView: ScreenshotScene())
        scene.frame = CGRect(origin: .zero, size: Self.size)

        let pickerSize = CGSize(
            width: PickerMetrics.width,
            height: PickerMetrics.height(forItemCount: store.items.count)
        )
        let picker = PickerPanel.background(
            containing: PickerView(model: model, onPaste: { _ in }, onClear: {})
        )
        picker.frame = CGRect(origin: .zero, size: pickerSize)

        // A window's shadow, drawn by a layer because the picker isn't its own window here.
        let shadow = NSView(frame: CGRect(
            // Just below the text cursor, as Sill places it.
            origin: CGPoint(x: ScreenshotScene.caret.x - 18, y: Self.size.height - ScreenshotScene.caret.y - 12 - pickerSize.height),
            size: pickerSize
        ))
        shadow.wantsLayer = true
        shadow.shadow = NSShadow()
        shadow.layer?.shadowColor = NSColor.black.cgColor
        shadow.layer?.shadowOpacity = 0.28
        shadow.layer?.shadowRadius = 24
        shadow.layer?.shadowOffset = CGSize(width: 0, height: -10)
        shadow.addSubview(picker)

        let root = NSView(frame: CGRect(origin: .zero, size: Self.size))
        root.addSubview(scene)
        root.addSubview(shadow)

        let window = NSWindow(
            contentRect: root.frame, styleMask: [.borderless], backing: .buffered, defer: false
        )
        window.appearance = NSAppearance(named: .aqua)
        window.contentView = root
        window.orderFrontRegardless()
        window.makeKey()
        // Let SwiftUI lay out and the glass settle.
        try await Task.sleep(for: .seconds(1))

        let bitmap = try #require(NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(Self.size.width * 2), pixelsHigh: Int(Self.size.height * 2),
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ))
        bitmap.size = Self.size
        root.cacheDisplay(in: root.bounds, to: bitmap)
        window.close()

        let png = try #require(bitmap.representation(using: .png, properties: [:]))
        try FileManager.default.createDirectory(
            at: output.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        try png.write(to: output)
    }

    /// A history like one built up while planning a trip, newest first.
    static func history() async throws -> HistoryStore {
        let store = HistoryStore()
        store.favicons = FaviconLoader()

        // A real file, so the row gets the system's PDF icon.
        let folder = FileManager.default.temporaryDirectory.appending(path: "SillScreenshot")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let pdf = folder.appending(path: "Yosemite Itinerary.pdf")
        try Data("%PDF-1.4\n".utf8).write(to: pdf)

        let entries: [ClipItem] = [
            ClipItem(text: "Pack: tent, headlamp, rain jacket, and the good trail mix."),
            ClipItem(kind: .image(landscape()), contents: [[.png: landscape()]]),
            ClipItem(text: "https://en.wikipedia.org/wiki/Yosemite_National_Park"),
            ClipItem(kind: .files([pdf]), contents: [[.fileURL: Data(pdf.absoluteString.utf8)]]),
            ClipItem(text: "Meet at the trailhead at 7:30. Parking fills up early on Saturdays."),
            ClipItem(text: "https://www.recreation.gov/camping/campgrounds/232447"),
        ]
        entries.forEach(store.add)

        // Wait for the website icons and the image's thumbnail.
        for _ in 0..<100 {
            let links = store.items.filter { $0.linkURL != nil }
            let iconsReady = links.allSatisfy { store.previews[$0.id]?.websiteIcon != nil }
            let thumbnailReady = store.items.contains { store.previews[$0.id]?.thumbnail != nil }
            if iconsReady && thumbnailReady { return store }
            try await Task.sleep(for: .milliseconds(100))
        }
        Issue.record("Website icons didn't arrive; is the Mac online?")
        return store
    }

    /// A small painted landscape, standing in for a copied photo.
    static func landscape() -> Data {
        let image = NSImage(size: NSSize(width: 1600, height: 1067), flipped: false) { rect in
            NSGradient(
                starting: NSColor(srgbRed: 0.98, green: 0.72, blue: 0.48, alpha: 1),
                ending: NSColor(srgbRed: 0.42, green: 0.58, blue: 0.88, alpha: 1)
            )!.draw(in: rect, angle: 90)
            func ridge(_ color: NSColor, _ points: [(CGFloat, CGFloat)]) {
                let path = NSBezierPath()
                path.move(to: .zero)
                points.forEach { path.line(to: NSPoint(x: $0.0, y: $0.1)) }
                path.line(to: NSPoint(x: rect.width, y: 0))
                path.close()
                color.setFill()
                path.fill()
            }
            ridge(NSColor(srgbRed: 0.45, green: 0.47, blue: 0.62, alpha: 1),
                  [(0, 560), (380, 820), (640, 640), (980, 900), (1300, 620), (1600, 760)])
            ridge(NSColor(srgbRed: 0.20, green: 0.33, blue: 0.30, alpha: 1),
                  [(0, 360), (300, 470), (700, 330), (1100, 500), (1600, 380)])
            return true
        }
        let tiff = image.tiffRepresentation!
        return NSBitmapImageRep(data: tiff)!.representation(using: .png, properties: [:])!
    }
}

/// A desktop with a notes app open, mid-sentence. Nothing in it comes from Sill except
/// the menu bar icon.
private struct ScreenshotScene: View {
    /// Where the text cursor is, from the top left.
    static let caret = CGPoint(x: 678, y: 338)

    var body: some View {
        ZStack(alignment: .topLeading) {
            wallpaper
            menuBar
            notesWindow
                .frame(width: 1040, height: 660)
                .offset(x: 200, y: 140)
        }
        .frame(width: 1440, height: 900, alignment: .topLeading)
        .environment(\.colorScheme, .light)
    }

    private var wallpaper: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.36, green: 0.30, blue: 0.62), Color(red: 0.13, green: 0.45, blue: 0.58)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
            // Soft glows. Blur doesn't draw when the screenshot is captured.
            RadialGradient(
                colors: [Color(red: 0.95, green: 0.55, blue: 0.45).opacity(0.65), .clear],
                center: UnitPoint(x: 0.15, y: 0.85), startRadius: 0, endRadius: 620
            )
            RadialGradient(
                colors: [Color(red: 0.40, green: 0.80, blue: 0.78).opacity(0.55), .clear],
                center: UnitPoint(x: 0.85, y: 0.15), startRadius: 0, endRadius: 600
            )
        }
        .frame(width: 1440, height: 900)
    }

    private var menuBar: some View {
        HStack(spacing: 20) {
            Text("Notebook").fontWeight(.bold)
            ForEach(["File", "Edit", "Format", "View", "Window", "Help"], id: \.self) { Text($0) }
            Spacer()
            Image(nsImage: MenuBarIcon.make())
                .renderingMode(.template)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(.white.opacity(0.25), in: RoundedRectangle(cornerRadius: 5))
            Image(systemName: "wifi")
            Image(systemName: "battery.100")
            Text("Tue Dec 8  9:41 AM")
        }
        .font(.system(size: 13, weight: .medium))
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .frame(width: 1440, height: 30)
        .background(.black.opacity(0.12))
    }

    private var notesWindow: some View {
        HStack(spacing: 0) {
            sidebar.frame(width: 280)
            Divider()
            note
        }
        .background(.white)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(.black.opacity(0.08))
        )
        .shadow(color: .black.opacity(0.35), radius: 40, y: 18)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                ForEach([Color.red, .yellow, .green], id: \.self) { color in
                    Circle().fill(color.opacity(0.9)).frame(width: 12, height: 12)
                }
            }
            .padding(.leading, 18)
            .frame(height: 52)

            ForEach(Array(notes.enumerated()), id: \.offset) { index, note in
                VStack(alignment: .leading, spacing: 3) {
                    Text(note.title).font(.system(size: 13, weight: .semibold))
                    Text(note.detail).font(.system(size: 12)).foregroundStyle(.secondary)
                }
                .lineLimit(1)
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    index == 0 ? Color(red: 0.85, green: 0.90, blue: 0.98) : .clear,
                    in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                )
                .padding(.horizontal, 10)
            }
            Spacer()
        }
        .background(Color(white: 0.965))
    }

    private let notes = [
        (title: "Weekend in Yosemite", detail: "Today  Saturday: Mist Trail"),
        (title: "Groceries", detail: "Yesterday  Oat milk, apples"),
        (title: "Gift ideas", detail: "Dec 3  A good pair of gloves"),
        (title: "Book club", detail: "Nov 28  Chapters 9–12"),
        (title: "Recipes to try", detail: "Nov 21  Lemon pasta"),
    ]

    private var note: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("December 8, 2026 at 9:38 AM")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
                .padding(.top, 20)
            Text("Weekend in Yosemite")
                .font(.system(size: 26, weight: .bold))
            VStack(alignment: .leading, spacing: 10) {
                Text("Saturday: Mist Trail to Vernal Fall, picnic by the river.")
                Text("Sunday: Glacier Point at sunrise, then home.")
                Text("Itinerary and park map are in the shared folder.")
                HStack(spacing: 0) {
                    Text("Campground booking: ")
                    // The text cursor.
                    Rectangle().fill(Color.accentColor).frame(width: 2, height: 18)
                }
            }
            .font(.system(size: 15))
            Spacer()
        }
        .padding(.horizontal, 40)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
