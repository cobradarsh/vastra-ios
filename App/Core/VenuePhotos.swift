import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// One picture from an image search.
struct ImageHit: Equatable {
    /// The full-size picture on the site that has it.
    var image: String
    /// The search engine's own smaller copy (works when the site refuses).
    var thumb: String
    /// The page the picture is on.
    var page: String
    var title: String
    var width = 0
    var height = 0
}

/// Pictures of a venue from Bing's image search page (no key, no account). Only the venue's name and area are
/// sent, never anything about the owner.
enum BingImages {
    static let desktopAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/16.5 Safari/605.1.15"
    static let phoneAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 16_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/16.5 Mobile/15E148 Safari/604.1"

    static func searchURL(_ query: String, base: String = "https://www.bing.com") -> URL? {
        guard var c = URLComponents(string: base + "/images/search") else { return nil }
        c.queryItems = [URLQueryItem(name: "q", value: query), URLQueryItem(name: "form", value: "HDRSC2"),
                        URLQueryItem(name: "first", value: "1")]
        return c.url
    }

    /// The results on a search page: each `<a class="iusc" m="{...}" href="...">` carries the picture's details as
    /// HTML-escaped JSON in its `m` attribute.
    static func parse(_ html: String) -> [ImageHit] {
        var hits: [ImageHit] = []
        var seen = Set<String>()
        var rest = html[...]
        while let mark = rest.range(of: "class=\"iusc\"") {
            // The tag around the mark: back to its "<a", forward to the end of the m and href values.
            let tagStart = rest[..<mark.lowerBound].range(of: "<a", options: .backwards)?.lowerBound ?? mark.lowerBound
            let window = rest[tagStart...].prefix(12000)
            rest = rest[mark.upperBound...]
            guard let m = attribute("m", in: window) else { continue }
            let json = entities(m)
            guard let d = json.data(using: .utf8),
                  let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] else { continue }
            let image = J.str(o["murl"])
            let thumb = J.str(o["turl"])
            guard image.hasPrefix("http") || thumb.hasPrefix("http") else { continue }
            let key = image.isEmpty ? thumb : image
            if seen.contains(key) { continue }
            seen.insert(key)
            var hit = ImageHit(image: image, thumb: thumb, page: J.str(o["purl"]),
                               title: entities(J.str(o["t"]).isEmpty ? J.str(o["desc"]) : J.str(o["t"])))
            if let href = attribute("href", in: window).map(entities) {
                hit.width = Int(query("expw", in: href) ?? "") ?? 0
                hit.height = Int(query("exph", in: href) ?? "") ?? 0
            }
            hits.append(hit)
        }
        return hits
    }

    /// The value of ` name="..."` in a piece of HTML (values are escaped, so the next quote ends them).
    static func attribute(_ name: String, in s: Substring) -> String? {
        for lead in [" ", "\n", "\t"] {
            guard let r = s.range(of: lead + name + "=\"") else { continue }
            let after = s[r.upperBound...]
            guard let end = after.firstIndex(of: "\"") else { return nil }
            return String(after[..<end])
        }
        return nil
    }

    /// Words of a venue's name that pictures of it carry in their title or address ("bier", "library"). Words any
    /// place could have ("the", "bar", "cafe") are left out, unless the name has nothing else.
    static func nameWords(_ name: String) -> [String] {
        let generic: Set<String> = ["the", "and", "bar", "pub", "cafe", "restaurant", "kitchen", "brewery", "brewpub",
                                    "bistro", "lounge", "club", "hotel", "house", "company", "grill", "diner", "eatery",
                                    "taproom", "microbrewery", "rooftop", "terrace", "garden", "dining", "room", "co"]
        let all = fold(name).split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init).filter { $0.count >= 2 }
        var out: [String] = []
        for w in all where w.count >= 3 && !generic.contains(w) && !out.contains(w) { out.append(w) }
        if out.isEmpty { for w in all where w != "the" && !out.contains(w) { out.append(w) } }
        return out
    }

    /// The hits that name the venue in their title, page address or picture address: all its telling words when it
    /// has one or two, any two when it has more. The search engine sometimes answers with pictures of something
    /// else entirely; those must not reach the stylist as the venue.
    static func naming(_ hits: [ImageHit], venue name: String) -> [ImageHit] {
        let words = nameWords(name)
        guard !words.isEmpty else { return [] }
        let need = min(words.count, 2)
        return hits.filter { h in
            let hay = fold(h.title + " " + h.page + " " + h.image)
            return words.filter { hay.contains($0) }.count >= need
        }
    }

    private static func fold(_ s: String) -> String {
        s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX")).lowercased()
    }

    static func query(_ name: String, in url: String) -> String? {
        URLComponents(string: url)?.queryItems?.first(where: { $0.name == name })?.value
    }

    /// Undoes HTML escaping: &quot; &amp; &lt; &gt; &#39; &#x27; and other numeric forms.
    static func entities(_ s: String) -> String {
        guard s.contains("&") else { return s }
        var out = ""
        var i = s.startIndex
        while i < s.endIndex {
            let c = s[i]
            if c == "&", let semi = s[i...].prefix(10).firstIndex(of: ";") {
                let name = String(s[s.index(after: i)..<semi])
                var rep: String?
                switch name {
                case "quot": rep = "\""
                case "amp": rep = "&"
                case "lt": rep = "<"
                case "gt": rep = ">"
                case "apos": rep = "'"
                case "nbsp": rep = " "
                default:
                    if name.hasPrefix("#x") || name.hasPrefix("#X"), let v = UInt32(name.dropFirst(2), radix: 16), let u = Unicode.Scalar(v) {
                        rep = String(Character(u))
                    } else if name.hasPrefix("#"), let v = UInt32(name.dropFirst()), let u = Unicode.Scalar(v) {
                        rep = String(Character(u))
                    }
                }
                if let r = rep {
                    out += r
                    i = s.index(after: semi)
                    continue
                }
            }
            out.append(c)
            i = s.index(after: i)
        }
        return out
    }
}

struct VenuePhotoFinder {
    var session: URLSession = URLSession(configuration: .ephemeral)
    var base = "https://www.bing.com"

    /// The search results for a query, or nothing when the page cannot be read.
    func search(_ query: String) async -> [ImageHit] {
        guard let url = BingImages.searchURL(query, base: base) else { return [] }
        var req = URLRequest(url: url, timeoutInterval: 15)
        req.setValue(BingImages.desktopAgent, forHTTPHeaderField: "User-Agent")
        req.setValue("text/html,application/xhtml+xml", forHTTPHeaderField: "Accept")
        req.setValue("en-IN,en;q=0.9", forHTTPHeaderField: "Accept-Language")
        guard let got = try? await session.data(for: req),
              (got.1 as? HTTPURLResponse)?.statusCode == 200,
              let html = String(data: got.0, encoding: .utf8) else { return [] }
        return BingImages.parse(html)
    }

    /// Pictures of a venue: the search results that name the place (see `BingImages.naming`). A thin page (the
    /// search engine sometimes sends one result, or results for something else) is asked for once more.
    func venueHits(_ query: String, name: String) async -> (found: Int, named: [ImageHit]) {
        var found = 0
        var named: [ImageHit] = []
        for attempt in 0..<2 {
            if attempt > 0 { try? await Task.sleep(nanoseconds: 1_500_000_000) }
            let hits = await search(query)
            found = max(found, hits.count)
            for h in BingImages.naming(hits, venue: name) where !named.contains(where: { $0.image == h.image && $0.thumb == h.thumb }) {
                named.append(h)
            }
            if named.count >= 4 { break }
        }
        return (found, named)
    }

    /// Downloads usable pictures from the first results, keeping the search order: each one upright, its long edge
    /// at most `maxEdge`, as JPEG. A site that refuses is replaced by the search engine's own copy.
    func fetch(_ hits: [ImageHit], limit: Int = 6, maxEdge: Int = 1024) async -> [(hit: ImageHit, jpeg: Data)] {
        let tried = Array(hits.prefix(limit * 2))
        var got = [Int: Data]()
        await withTaskGroup(of: (Int, Data?).self) { group in
            for (i, hit) in tried.enumerated() {
                group.addTask {
                    if !hit.image.isEmpty, let d = await download(hit.image, maxEdge: maxEdge, minEdge: 360) { return (i, d) }
                    if !hit.thumb.isEmpty, let d = await download(hit.thumb, maxEdge: maxEdge, minEdge: 200) { return (i, d) }
                    return (i, nil)
                }
            }
            for await (i, d) in group { if let d = d { got[i] = d } }
        }
        var out: [(hit: ImageHit, jpeg: Data)] = []
        for i in tried.indices {
            guard let d = got[i] else { continue }
            out.append((hit: tried[i], jpeg: d))
            if out.count == limit { break }
        }
        return out
    }

    private func download(_ link: String, maxEdge: Int, minEdge: Int) async -> Data? {
        guard let url = URL(string: link), url.scheme == "https" || url.scheme == "http" else { return nil }
        var req = URLRequest(url: url, timeoutInterval: 8)
        req.setValue(BingImages.phoneAgent, forHTTPHeaderField: "User-Agent")
        req.setValue("image/avif,image/webp,image/jpeg,image/png,image/*;q=0.8", forHTTPHeaderField: "Accept")
        guard let got = try? await session.data(for: req),
              (got.1 as? HTTPURLResponse)?.statusCode == 200,
              got.0.count > 4000, got.0.count < 25_000_000,
              let size = ImageOps.size(got.0), min(size.w, size.h) >= minEdge else { return nil }
        return ImageOps.prepared(got.0, maxEdge: maxEdge, quality: 0.8)
    }
}
