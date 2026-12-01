import AppKit
import Testing
@testable import ClipStackKit

private func pngData(width: Int) throws -> Data {
    let bitmap = try #require(NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: width,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    ))
    return try #require(bitmap.representation(using: .png, properties: [:]))
}

/// A stand-in for the web that remembers what was asked for.
private actor FakeWeb {
    private(set) var requests: [String] = []
    private let pages: [String: Data]

    init(_ pages: [String: Data]) {
        self.pages = pages
    }

    func respond(to url: URL) -> FaviconLoader.Response? {
        requests.append(url.absoluteString)
        return pages[url.absoluteString].map { FaviconLoader.Response(data: $0, url: url) }
    }

    nonisolated var fetch: FaviconLoader.Fetch {
        { url, _ in await self.respond(to: url) }
    }
}

struct WebsiteIconTests {
    private let page = URL(string: "https://example.com/")!

    private func candidates(_ html: String) -> [String] {
        WebsiteIcon.candidates(html: html, page: page).map(\.absoluteString)
    }

    @Test(arguments: [
        ("https://example.com/reset?token=secret#part", "https://example.com/"),
        ("http://user:password@Example.com:80/a", "https://example.com/"),
        ("https://docs.example.com:8443/private/file", "https://docs.example.com:8443/"),
    ])
    func contactsOnlyTheFrontPage(link: String, expected: String) throws {
        let url = try #require(URL(string: link))
        #expect(WebsiteIcon.site(for: url)?.absoluteString == expected)
    }

    @Test(arguments: [
        "http://localhost:3000/", "https://192.168.1.1/admin", "http://[::1]/",
        "https://printer.local/", "https://wiki.internal/page", "https://intranet/",
        "ftp://example.com/file",
    ])
    func leavesPrivateAddressesAlone(link: String) throws {
        let url = try #require(URL(string: link))
        #expect(WebsiteIcon.site(for: url) == nil)
    }

    @Test func prefersTheTabIconNearTheSizeShown() {
        let html = """
            <head>
            <link rel="apple-touch-icon" href="/touch.png">
            <link rel="icon" sizes="16x16" href="/small.png">
            <link rel="icon" sizes="192x192" href="/huge.png">
            <LINK REL='shortcut icon' sizes='48x48' HREF='img/right.png?a=1&amp;b=2'>
            <link rel="icon" type="image/svg+xml" href="/vector.svg">
            <link rel="stylesheet" href="/style.css">
            </head>
            """
        #expect(candidates(html) == [
            "https://example.com/img/right.png?a=1&b=2",
            "https://example.com/huge.png",
            "https://example.com/small.png",
            "https://example.com/vector.svg",
            "https://example.com/touch.png",
            "https://example.com/favicon.ico",
        ])
    }

    @Test func ignoresIconsAtUnsafeAddresses() {
        let html = """
            <link rel="icon" href="http://example.com/plain.png">
            <link rel="icon" href="https://127.0.0.1/local.png">
            """
        #expect(candidates(html) == ["https://example.com/favicon.ico"])
    }

    @Test func readsAnIconWrittenIntoThePage() throws {
        let url = try #require(URL(string: "data:image/png;base64,AQID"))
        #expect(WebsiteIcon.inlineData(url) == Data([1, 2, 3]))
    }
}

struct FaviconLoaderTests {
    private let link = URL(string: "https://example.com/reset?token=secret")!

    @Test func fetchesOnceAndNeverRequestsTheCopiedLink() async throws {
        let web = FakeWeb([
            "https://example.com/": Data(#"<link rel="icon" href="/i.png">"#.utf8),
            "https://example.com/i.png": try pngData(width: 128),
        ])
        let loader = FaviconLoader(fetch: web.fetch)

        let first = await loader.icon(for: link)
        let second = await loader.icon(for: try #require(URL(string: "https://example.com/other")))

        #expect(first?.width == FaviconLoader.pixelSize)
        #expect(second != nil)
        #expect(loader.rememberedIcon(for: link) != nil)
        // The usual icon address is asked for alongside the page, in case it's needed.
        #expect(await web.requests.sorted() == [
            "https://example.com/", "https://example.com/favicon.ico", "https://example.com/i.png",
        ])
    }

    @Test func fallsBackToTheUsualAddress() async throws {
        let web = FakeWeb(["https://example.com/favicon.ico": try pngData(width: 16)])
        let icon = await FaviconLoader(fetch: web.fetch).icon(for: link)
        #expect(icon != nil)
    }

    @Test func usesTheEarlyAnswerWhenThePageMovedToAnotherHost() async throws {
        let moved = URL(string: "https://www.example.com/")!
        let icon = try pngData(width: 32)
        let fetch: FaviconLoader.Fetch = { url, _ in
            switch url.absoluteString {
            case "https://example.com/": .init(data: Data("<html>".utf8), url: moved)
            case "https://example.com/favicon.ico": .init(data: icon, url: url)
            default: nil
            }
        }
        #expect(await FaviconLoader(fetch: fetch).icon(for: link) != nil)
    }

    @Test func aSharpIconAtTheUsualAddressDoesNotWaitForThePage() async throws {
        let icon = try pngData(width: 48)
        let requests = FakeWeb([:])
        let fetch: FaviconLoader.Fetch = { url, _ in
            _ = await requests.respond(to: url)
            switch url.absoluteString {
            case "https://example.com/favicon.ico":
                return .init(data: icon, url: url)
            case "https://example.com/":
                try? await Task.sleep(for: .seconds(30))
                return .init(data: Data(#"<link rel="icon" href="/i.png">"#.utf8), url: url)
            default:
                return nil
            }
        }
        let clock = ContinuousClock()
        let start = clock.now
        #expect(await FaviconLoader(fetch: fetch).icon(for: link)?.width == FaviconLoader.pixelSize)
        #expect(clock.now - start < .seconds(5))
        #expect(await !requests.requests.contains("https://example.com/i.png"))
    }

    @Test func aSmallIconAtTheUsualAddressGivesWayToTheOneThePageNames() async throws {
        let web = FakeWeb([
            "https://example.com/": Data(#"<link rel="icon" href="/i.png">"#.utf8),
            "https://example.com/i.png": try pngData(width: 128),
            "https://example.com/favicon.ico": try pngData(width: 16),
        ])
        #expect(await FaviconLoader(fetch: web.fetch).icon(for: link)?.width == FaviconLoader.pixelSize)
    }

    @Test func picksTheSmallestSizeThatIsBigEnough() throws {
        #expect(FaviconLoader.decode(try pngData(width: 16))?.width == 16)
        #expect(FaviconLoader.decode(try pngData(width: 256))?.width == FaviconLoader.pixelSize)
    }

    @Test func givesNothingForAnUnreadableImageAndTriesAgainLater() async {
        let web = FakeWeb(["https://example.com/favicon.ico": Data("<html>".utf8)])
        let loader = FaviconLoader(fetch: web.fetch)
        #expect(await loader.icon(for: link) == nil)
        #expect(await loader.icon(for: link) == nil)
        #expect(await web.requests.count == 4)
    }

    @Test func historyShowsIconsOnlyWhileTheyAreOn() async throws {
        let web = FakeWeb(["https://example.com/favicon.ico": try pngData(width: 32)])
        let store = HistoryStore()
        let clip = ClipItem(text: link.absoluteString)
        store.add(clip)
        store.add(ClipItem(text: "see https://example.com for more"))
        #expect(await web.requests.isEmpty)

        store.favicons = FaviconLoader(fetch: web.fetch)
        for _ in 0..<200 where store.previews[clip.id] == nil {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(store.previews[clip.id]?.websiteIcon != nil)
        #expect(store.previews.count == 1)

        store.favicons = nil
        #expect(store.previews.isEmpty)
    }
}
