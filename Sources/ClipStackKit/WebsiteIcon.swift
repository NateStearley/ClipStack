import Foundation

/// Works out where a website keeps the icon browsers show on its tab.
///
/// A copied link can carry a one-time sign-in code or a private document address, so
/// nothing here ever requests the link itself: only the site's front page and icon.
nonisolated enum WebsiteIcon {
    /// The front page of the site a link points to, or `nil` if it shouldn't be contacted.
    static func site(for link: URL) -> URL? {
        guard let scheme = link.scheme?.lowercased(), scheme == "https" || scheme == "http",
              let host = link.host(percentEncoded: false)?.lowercased(), isPublic(host)
        else { return nil }

        // Built from scratch, leaving the path, query, and any user name behind.
        var site = URLComponents()
        site.scheme = "https"
        site.host = host
        // A web server's usual unencrypted port means nothing over HTTPS.
        if link.port != 80 { site.port = link.port }
        site.path = "/"
        return site.url
    }

    /// Whether a host is a name on the public internet, as opposed to this Mac,
    /// the local network, or a bare address.
    static func isPublic(_ host: String) -> Bool {
        let privateSuffixes = [
            ".local", ".localhost", ".internal", ".lan", ".home", ".home.arpa", ".test",
        ]
        let labels = host.split(separator: ".")
        guard labels.count > 1, !host.contains(":"),
              !privateSuffixes.contains(where: host.hasSuffix) else { return false }
        // Names end in a word; IP addresses end in a number.
        return labels.last?.contains(where: \.isLetter) == true
    }

    /// Where to look for the icon, best first. `html` is the site's front page, and
    /// `page` is the address it was served from.
    static func candidates(html: String, page: URL) -> [URL] {
        let linkTag = /<link\b[^>]*>/.ignoresCase()
        var ranked: [(rank: Int, url: URL)] = []

        for match in html.matches(of: linkTag) {
            let attributes = attributes(of: String(match.output))
            let relation = attributes["rel", default: ""].lowercased().split(whereSeparator: \.isWhitespace)
            guard let address = attributes["href"], !address.isEmpty,
                  let url = URL(string: address, relativeTo: page)?.absoluteURL,
                  url.scheme == "data" || isSafe(url) else { continue }

            let isTabIcon = relation.contains("icon")
            let isTouchIcon = relation.contains { $0.hasPrefix("apple-touch-icon") }
            guard isTabIcon || isTouchIcon else { continue }

            var rank = isTabIcon ? sizeRank(attributes["sizes"]) : 300
            // Vector icons don't always draw correctly outside a browser.
            if url.pathExtension.lowercased() == "svg"
                || attributes["type"]?.lowercased().contains("svg") == true { rank = 200 }
            // Icons meant for one color scheme, usually dark, come after general ones.
            if attributes["media"] != nil { rank += 50 }
            ranked.append((rank, url))
        }

        var urls = ranked.sorted { $0.rank < $1.rank }.map(\.url)
        // Browsers try this address when a page names no icon.
        urls.append(usualIcon(of: page))
        var seen: Set<URL> = []
        return urls.filter { seen.insert($0).inserted }
    }

    /// The address browsers try when a page names no icon.
    static func usualIcon(of page: URL) -> URL {
        URL(string: "/favicon.ico", relativeTo: page)?.absoluteURL ?? page
    }

    static func isUsualIcon(_ url: URL) -> Bool {
        url.path == "/favicon.ico" && url.query == nil
    }

    /// Whether an address found on a page, or in a redirect, may be requested.
    static func isSafe(_ url: URL) -> Bool {
        url.scheme?.lowercased() == "https"
            && url.host(percentEncoded: false).map { isPublic($0.lowercased()) } == true
    }

    /// The bytes of an icon written directly into the page.
    static func inlineData(_ url: URL) -> Data? {
        let text = url.absoluteString
        guard url.scheme == "data", let comma = text.firstIndex(of: ",") else { return nil }
        let body = String(text[text.index(after: comma)...])
        guard let decoded = body.removingPercentEncoding else { return nil }
        return text[..<comma].hasSuffix(";base64")
            ? Data(base64Encoded: decoded, options: .ignoreUnknownCharacters)
            : Data(decoded.utf8)
    }

    /// Lower is better. Rows draw the icon at about 40 pixels on a Retina display.
    private static func sizeRank(_ sizes: String?) -> Int {
        let largest = sizes?.lowercased()
            .split(whereSeparator: \.isWhitespace)
            .compactMap { $0.split(separator: "x").first.flatMap { Int($0) } }
            .max()
        guard let largest else { return 100 }
        // Big enough: prefer the smallest. Too small: prefer the biggest.
        return largest >= 32 ? min(largest, 99) : 150 - largest
    }

    private static func attributes(of tag: String) -> [String: String] {
        let pattern = /([a-zA-Z-]+)\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s"'>]+))/
        var result: [String: String] = [:]
        for match in tag.matches(of: pattern) {
            let value = match.output.2 ?? match.output.3 ?? match.output.4 ?? ""
            result[match.output.1.lowercased()] = String(value).replacing("&amp;", with: "&")
        }
        return result
    }
}
