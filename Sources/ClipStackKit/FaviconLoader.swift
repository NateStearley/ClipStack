import Foundation
import ImageIO

/// Fetches website icons, once per site, and keeps a limited number in memory only.
final class FaviconLoader {
    /// What came back from a request, and the address that finally served it.
    nonisolated struct Response: Sendable {
        let data: Data
        let url: URL
    }

    /// Requests an address, reading no more than `limit` bytes. `nil` if it failed.
    typealias Fetch = @Sendable (_ url: URL, _ limit: Int) async -> Response?

    private nonisolated static let pageLimit = 512 * 1024
    private nonisolated static let iconLimit = 1024 * 1024
    /// Stops a page that lists many icons from causing many requests.
    private nonisolated static let attempts = 4
    /// Rows draw the icon 20 points wide, which is this many pixels on a Retina display.
    /// Keeping nothing larger makes each icon about 6 KB in memory.
    nonisolated static let pixelSize = 40
    /// An icon from the usual address at least this wide is used as it is. A smaller
    /// one would look soft, so the page is checked for a better one first.
    nonisolated static let sharpEnough = 32
    /// How many sites' icons are remembered. Past this the system discards some, as
    /// it also does when memory is short. A discarded icon is fetched again if needed.
    nonisolated static let rememberedSites = 100

    private let fetch: Fetch
    private let icons = NSCache<NSURL, CGImage>()
    private var loading: [URL: Task<CGImage?, Never>] = [:]

    init(fetch: @escaping Fetch = WebRequest.fetch) {
        self.fetch = fetch
        icons.countLimit = Self.rememberedSites
    }

    /// The icon of the site `link` points to, if it has been fetched already. Lets a
    /// row show its icon at once instead of a moment later.
    func rememberedIcon(for link: URL) -> CGImage? {
        WebsiteIcon.site(for: link).flatMap { icons.object(forKey: $0 as NSURL) }
    }

    /// The icon of the site `link` points to.
    func icon(for link: URL) async -> CGImage? {
        guard let site = WebsiteIcon.site(for: link) else { return nil }
        if let icon = icons.object(forKey: site as NSURL) { return icon }
        if let task = loading[site] { return await task.value }

        let task = Task { [fetch] in await Self.load(site, using: fetch) }
        loading[site] = task
        let icon = await task.value
        loading[site] = nil
        // Failures aren't remembered, so copying the link again retries.
        if let icon { icons.setObject(icon, forKey: site as NSURL) }
        return icon
    }

    /// Runs off the main actor: reading a page and decoding images takes a while.
    ///
    /// The front page and the usual icon address are asked for together. Most sites
    /// have an icon at the usual address, and if a sharp one arrives first it is used
    /// without waiting for the page. Otherwise the page says where better ones are.
    @concurrent
    private static func load(_ site: URL, using fetch: @escaping Fetch) async -> CGImage? {
        let usualAddress = WebsiteIcon.usualIcon(of: site)

        return await withTaskGroup(of: Arrival.self) { requests in
            // Whatever is still in progress when the icon is found is stopped.
            defer { requests.cancelAll() }
            requests.addTask { .usualIcon(await fetch(usualAddress, iconLimit)?.data) }
            requests.addTask { .page(await fetch(site, pageLimit)) }

            var usual: CGImage?
            var usualHasArrived = false
            // Some sites refuse the front page but still serve the usual icon address.
            var page: Response?
            waiting: while let arrival = await requests.next() {
                switch arrival {
                case .usualIcon(let data):
                    usualHasArrived = true
                    usual = data.flatMap { decode($0) }
                    if let usual, usual.width >= sharpEnough { return usual }
                case .page(let response):
                    page = response
                    break waiting
                case .namedIcon:
                    break
                }
            }

            let html = page.map { String(decoding: $0.data, as: UTF8.self) } ?? ""
            let candidates = WebsiteIcon.candidates(html: html, page: page?.url ?? site)
            for url in candidates.prefix(attempts) {
                if url.scheme == "data" {
                    if let image = WebsiteIcon.inlineData(url).flatMap({ decode($0) }) { return image }
                } else if WebsiteIcon.isUsualIcon(url) {
                    if !usualHasArrived, case .usualIcon(let data)? = await requests.next() {
                        usualHasArrived = true
                        usual = data.flatMap { decode($0) }
                    }
                    if let usual { return usual }
                    // The page may have been served from another host, such as "www".
                    // The early request normally follows the same redirect; if not, ask there.
                    if url != usualAddress,
                       let image = await fetch(url, iconLimit).flatMap({ decode($0.data) }) {
                        return image
                    }
                } else {
                    // The usual icon may still be on its way. If it turns up first, and
                    // is sharp, there's no need to wait for this one.
                    requests.addTask { .namedIcon(await fetch(url, iconLimit)?.data) }
                    waiting: while let arrival = await requests.next() {
                        switch arrival {
                        case .usualIcon(let data):
                            usualHasArrived = true
                            usual = data.flatMap { decode($0) }
                            if let usual, usual.width >= sharpEnough { return usual }
                        case .namedIcon(let data):
                            if let image = data.flatMap({ decode($0) }) { return image }
                            break waiting
                        case .page:
                            break
                        }
                    }
                }
            }
            return nil
        }
    }

    private nonisolated enum Arrival: Sendable {
        case usualIcon(Data?)
        case page(Response?)
        /// An icon the page names.
        case namedIcon(Data?)
    }

    /// Reads an image at the size rows draw it. From the several sizes an `.ico` file
    /// holds, picks the smallest that is big enough, or else the biggest.
    nonisolated static func decode(_ data: Data, pixelSize: Int = pixelSize) -> CGImage? {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions) else {
            return nil
        }
        var best: (index: Int, width: Int)?
        for index in 0..<CGImageSourceGetCount(source) {
            let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil)
                as? [CFString: Any]
            guard let width = properties?[kCGImagePropertyPixelWidth] as? Int, width > 0 else {
                continue
            }
            guard let current = best else {
                best = (index, width)
                continue
            }
            let isBetter = current.width >= pixelSize
                ? width >= pixelSize && width < current.width
                : width > current.width
            if isBetter { best = (index, width) }
        }
        guard let best else { return nil }
        let options = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: pixelSize,
        ] as CFDictionary
        return CGImageSourceCreateThumbnailAtIndex(source, best.index, options)
    }
}

/// Plain HTTPS requests that leave no trace: no cookies, cache, or saved logins.
nonisolated enum WebRequest {
    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCredentialStorage = nil
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = 6
        configuration.timeoutIntervalForResource = 12
        return URLSession(configuration: configuration)
    }()

    @Sendable
    static func fetch(_ url: URL, limit: Int) async -> FaviconLoader.Response? {
        guard WebsiteIcon.isSafe(url) else { return nil }
        let task = session.dataTask(with: url)
        // Stops the download when the answer is no longer wanted.
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                task.delegate = Download(limit: limit, continuation: continuation)
                task.resume()
            }
        } onCancel: {
            task.cancel()
        }
    }
}

/// Collects one response, up to a size limit, and refuses to follow a redirect off the
/// public, encrypted web. A web page is only read as far as the end of its head, which
/// is where icons are named: the rest can be many times longer.
///
/// Safe to share because URLSession calls a task's delegate one method at a time.
private nonisolated final class Download: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private let limit: Int
    private let continuation: CheckedContinuation<FaviconLoader.Response?, Never>
    private var data = Data()
    /// Set when the download is stopped on purpose, with everything that was wanted.
    private var hasEnough = false

    /// Where the part of a page that names icons ends.
    private static let endOfHead = ["</head", "</HEAD", "<body", "<BODY"].map { Data($0.utf8) }

    init(limit: Int, continuation: CheckedContinuation<FaviconLoader.Response?, Never>) {
        self.limit = limit
        self.continuation = continuation
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) {
        let isAllowed = request.url.map(WebsiteIcon.isSafe) ?? false
        completionHandler(isAllowed ? request : nil)
    }

    func urlSession(
        _ session: URLSession, dataTask: URLSessionDataTask, didReceive chunk: Data
    ) {
        guard !hasEnough else { return }
        // A marker can be split across two chunks, so look again at the last few bytes.
        let searchStart = max(data.startIndex, data.endIndex - 6)
        data.append(chunk.prefix(limit - data.count))

        let isPage = dataTask.response?.mimeType?.lowercased().contains("html") == true
        let reachedEndOfHead = isPage && Self.endOfHead.contains {
            data.range(of: $0, in: searchStart..<data.endIndex) != nil
        }
        // The start of a long page is all that's needed.
        if data.count >= limit || reachedEndOfHead {
            hasEnough = true
            dataTask.cancel()
        }
    }

    func urlSession(
        _ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?
    ) {
        // Stopping at the limit reports an error, but the data is what was asked for.
        guard error == nil || hasEnough,
              let response = task.response as? HTTPURLResponse, response.statusCode == 200,
              let url = response.url else {
            continuation.resume(returning: nil)
            return
        }
        continuation.resume(returning: FaviconLoader.Response(data: data, url: url))
    }
}
