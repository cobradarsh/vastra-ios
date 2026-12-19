import Foundation

/// What the stylist said for one new piece.
struct ItemTags: Codable, Equatable {
    var index = 0
    var name = ""
    var kind = ""
    var colors: [NamedColor] = []
    var pattern = ""
    var fabric = ""
    var fit = ""
    var formality = 0
    var warmth = 0
    var season = ""
    var notes = ""
}

extension ItemTags {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        index = c.v(.index, 0)
        name = c.v(.name, "")
        kind = c.v(.kind, "")
        colors = c.v(.colors, [])
        pattern = c.v(.pattern, "")
        fabric = c.v(.fabric, "")
        fit = c.v(.fit, "")
        formality = c.v(.formality, 0)
        warmth = c.v(.warmth, 0)
        season = c.v(.season, "")
        notes = c.v(.notes, "")
    }
}

/// Turns the stylist's JSON into the app's values, checking what can be checked (codes that exist, colours that
/// are colours, numbers in range).
enum Answers {
    static func decode<T: Decodable>(_ type: T.Type, from text: String) -> T? {
        guard let o = J.object(in: text), let d = try? JSONSerialization.data(withJSONObject: o) else { return nil }
        return try? JSONDecoder().decode(T.self, from: d)
    }

    /// A colour with a usable hex value (taken from its name when the hex is missing or wrong).
    static func color(_ c: NamedColor) -> NamedColor? {
        let name = c.name.trimmed.capitalizedFirst
        if let rgb = RGB(hex: c.hex) { return NamedColor(name: name.isEmpty ? ColorName.name(rgb) : name, hex: rgb.hex) }
        if let known = ColorName.table.first(where: { $0.0.lowercased() == name.lowercased() }) {
            return NamedColor(name: known.0, hex: known.1)
        }
        return name.isEmpty ? nil : NamedColor(name: name, hex: "")
    }

    static func colors(_ list: [NamedColor]) -> [NamedColor] {
        var seen = Set<String>()
        return list.compactMap(color).filter { seen.insert($0.name.lowercased()).inserted }
    }

    static func venue(_ text: String) -> VenueBrief? {
        guard var v = decode(VenueBrief.self, from: text) else { return nil }
        let open = v.openAtTime.lowercased()
        v.openAtTime = ["yes", "no"].contains(open) ? open : "unknown"
        v.sources = v.sources.filter { $0.url.hasPrefix("http") }
        var seen = Set<String>()
        v.sources = v.sources.filter { seen.insert($0.url).inserted }
        v.notes = v.notes.filter { !$0.trimmed.isEmpty }
        v.interiorColors = v.interiorColors.filter { !$0.trimmed.isEmpty }
        if v.imageQuery.trimmed.isEmpty, v.found, !v.name.isEmpty {
            v.imageQuery = [v.name, v.branch, v.city, "interior"].filter { !$0.trimmed.isEmpty }.joined(separator: " ")
        }
        return v
    }

    /// A look with only the pieces that exist, each once; nil when nothing is left.
    static func look(_ l: Look, codes: Set<String>) -> Look? {
        var out = l
        var seen = Set<String>()
        out.items = l.items.compactMap { item in
            guard let code = Catalog.normalize(item.code), codes.contains(code), seen.insert(code).inserted else { return nil }
            var i = item
            i.code = code
            return i
        }
        out.styling = l.styling.filter { !$0.trimmed.isEmpty }
        out.title = l.title.trimmed.isEmpty ? "Look" : l.title.trimmed
        return out.items.isEmpty ? nil : out
    }

    static func ask(_ text: String, items: [WardrobeItem], photoLabels: [String]) -> AskResult? {
        guard var r = decode(AskResult.self, from: text) else { return nil }
        let codes = Set(items.map { $0.code.uppercased() })
        r.looks = r.looks.compactMap { look($0, codes: codes) }
        r.palette = colors(r.palette)
        let labels = Set(photoLabels.map { $0.uppercased() })
        r.photosUsed = r.photosUsed.map { $0.trimmed.uppercased().filter { !"[]".contains($0) } }.filter { labels.contains($0) }
        r.avoid = r.avoid.filter { !$0.trimmed.isEmpty }
        r.buy = r.buy.filter { !$0.item.trimmed.isEmpty }
        // An answer with nothing in it at all is not an answer.
        if r.read.trimmed.isEmpty, r.looks.isEmpty, r.buy.isEmpty { return nil }
        return r
    }

    static func mirror(_ text: String, items: [WardrobeItem]) -> MirrorReport? {
        guard var r = decode(MirrorReport.self, from: text) else { return nil }
        let codes = Set(items.map { $0.code.uppercased() })
        r.score = min(max((r.score * 10).rounded() / 10, 0), 10)
        r.swaps = r.swaps.map { s in
            var s = s
            if let c = Catalog.normalize(s.code), codes.contains(c) { s.code = c } else { s.code = "" }
            return s
        }.filter { !$0.replace.trimmed.isEmpty || !$0.with.trimmed.isEmpty }
        r.tweaks = r.tweaks.filter { !$0.title.trimmed.isEmpty }
        r.bestColors = colors(r.bestColors)
        r.avoidColors = colors(r.avoidColors)
        if let rgb = RGB(hex: r.me.skinHex) { r.me.skinHex = rgb.hex } else { r.me.skinHex = "" }
        r.working = r.working.filter { !$0.trimmed.isEmpty }
        r.grooming = r.grooming.filter { !$0.trimmed.isEmpty }
        if r.headline.trimmed.isEmpty, r.summary.trimmed.isEmpty, r.tweaks.isEmpty { return nil }
        return r
    }

    static func tags(_ text: String) -> [ItemTags] {
        guard let o = J.object(in: text) else { return [] }
        let list = J.dicts(o["items"])
        return list.compactMap { d -> ItemTags? in
            guard let data = try? JSONSerialization.data(withJSONObject: d),
                  var t = try? JSONDecoder().decode(ItemTags.self, from: data) else { return nil }
            t.colors = colors(t.colors)
            t.formality = min(max(t.formality, 0), 5)
            t.warmth = min(max(t.warmth, 0), 3)
            return t
        }
    }

    /// Fills the profile's empty fields from a mirror check's read (fields the owner set are kept).
    /// Written as plain assignments: a local function writing the copy through key paths made the iOS 27
    /// compiler (Swift 6.4) crash once this was inlined.
    @inline(never)
    static func learn(_ profile: StyleProfile, from r: MirrorReport, date: Date, overwrite: Bool) -> StyleProfile {
        let me = r.me
        var p = profile
        p.skinTone = pick(profile.skinTone, me.skinTone, overwrite)
        p.undertone = pick(profile.undertone, me.undertone, overwrite)
        p.skinHex = pick(profile.skinHex, me.skinHex, overwrite)
        p.contrast = pick(profile.contrast, me.contrast, overwrite)
        p.bodyType = pick(profile.bodyType, me.bodyType, overwrite)
        p.build = pick(profile.build, me.build, overwrite)
        p.faceShape = pick(profile.faceShape, me.faceShape, overwrite)
        p.facialFullness = pick(profile.facialFullness, me.facialFullness, overwrite)
        p.hair = pick(profile.hair, me.hair, overwrite)
        let best: [NamedColor] = (overwrite || profile.bestColors.isEmpty) && !r.bestColors.isEmpty ? r.bestColors : profile.bestColors
        let avoid: [NamedColor] = (overwrite || profile.avoidColors.isEmpty) && !r.avoidColors.isEmpty ? r.avoidColors : profile.avoidColors
        p.bestColors = best
        p.avoidColors = avoid
        p.learnedFrom = "your mirror check of \(Clock.format(date, "d MMM yyyy"))"
        p.updated = date
        return p
    }

    /// The new value when there is one and the old field is empty (or may be replaced); else the old value.
    private static func pick(_ old: String, _ new: String, _ overwrite: Bool) -> String {
        let v = new.trimmed
        if v.isEmpty { return old }
        return overwrite || old.trimmed.isEmpty ? v : old
    }
}
