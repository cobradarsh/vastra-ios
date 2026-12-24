import Foundation
import CoreGraphics
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

// Checks of the app's Foundation-only core. Run by tests/run.sh (in Indian time, TZ=Asia/Kolkata):
//   coretests [http://127.0.0.1:<port> of tests/mock_api.py]
// Every value here is made up.

var checks = 0
var failures = 0

func check(_ ok: Bool, _ what: String, line: UInt = #line) {
    checks += 1
    if !ok {
        failures += 1
        print("FAIL (line \(line)): \(what)")
    }
}

func before(_ a: String, _ b: String, in s: String) -> Bool {
    guard let x = s.range(of: a), let y = s.range(of: b) else { return false }
    return x.lowerBound < y.lowerBound
}

let ist = TimeZone(identifier: "Asia/Kolkata")!

func istCalendar() -> Calendar {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = ist
    return cal
}

/// A moment in Indian time.
func at(_ y: Int, _ mo: Int, _ d: Int, _ h: Int, _ mi: Int = 0) -> Date {
    istCalendar().date(from: DateComponents(year: y, month: mo, day: d, hour: h, minute: mi))!
}

func wardrobe() -> [WardrobeItem] {
    var u1 = WardrobeItem(code: "U1", category: .upper)
    u1.name = "Navy linen shirt"
    u1.colors = [NamedColor(name: "Navy", hex: "#1C2541")]
    u1.formality = 3
    u1.tagged = true
    var u2 = WardrobeItem(code: "U2", category: .upper)
    u2.name = "Olive polo"
    var l1 = WardrobeItem(code: "L1", category: .lower)
    l1.name = "Stone chinos"
    l1.tagged = true
    var f1 = WardrobeItem(code: "F1", category: .footwear)
    f1.name = "Tan loafers"
    f1.tagged = true
    var a1 = WardrobeItem(code: "A1", category: .accessory)
    a1.kind = "steel watch"
    a1.tagged = true
    // Out of order on purpose.
    return [u2, a1, l1, u1, f1]
}

/// A plain picture, as JPEG.
func picture(_ w: Int, _ h: Int, _ color: RGB) -> Data {
    guard let ctx = ImageOps.context(width: w, height: h) else { return Data() }
    ctx.setFillColor(red: color.r, green: color.g, blue: color.b, alpha: 1)
    ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
    guard let img = ctx.makeImage() else { return Data() }
    return ImageOps.jpeg(img, quality: 0.8) ?? Data()
}

/// The API's content blocks for a message (the app's own version reads the pictures from its files).
func content(_ blocks: [SentBlock], files: [String: Data], cacheLast: Bool = true) -> [[String: Any]] {
    var out: [[String: Any]] = []
    for b in blocks {
        if !b.file.isEmpty {
            guard let d = files[b.file] else { continue }
            out.append(["type": "image",
                        "source": ["type": "base64", "media_type": "image/jpeg", "data": d.base64EncodedString()] as [String: Any]])
        } else if !b.text.isEmpty {
            out.append(["type": "text", "text": b.text])
        }
    }
    if cacheLast, !out.isEmpty { out[out.count - 1]["cache_control"] = ["type": "ephemeral"] }
    return out
}

/// Problems with a schema for structured outputs: every object closed and with all its fields required.
func strictSchema(_ node: Any, path: String = "$") -> [String] {
    var problems: [String] = []
    guard let o = node as? [String: Any] else { return problems }
    if (o["type"] as? String) == "object" {
        let props = (o["properties"] as? [String: Any]) ?? [:]
        let req = Set((o["required"] as? [String]) ?? [])
        if Set(props.keys) != req { problems.append("\(path): required differs from properties") }
        if (o["additionalProperties"] as? Bool) != false { problems.append("\(path): additionalProperties is not false") }
        for (k, v) in props { problems += strictSchema(v, path: path + "." + k) }
    }
    if let items = o["items"] { problems += strictSchema(items, path: path + "[]") }
    return problems
}

/// The last field of each entry, for every list of objects in a schema.
func rowEnds(_ node: JNode) -> [String] {
    guard case let .obj(fields) = node else { return [] }
    var out: [String] = []
    for (name, value) in fields {
        if name == "items", case let .obj(item) = value {
            for (key, props) in item where key == "properties" {
                if case let .obj(list) = props, let last = list.last { out.append(last.0) }
            }
        }
        out += rowEnds(value)
    }
    return out
}

// MARK: The models offered

func testModelChoice() {
    let ids = ClaudeModel.all.map { $0.id }
    check(ClaudeModel.default == "claude-opus-5-6" && ids.first == ClaudeModel.default, "the newest Opus is the default and comes first")
    check(ids == ["claude-opus-5-6", "claude-fable-5-2", "claude-sonnet-5-6", "claude-haiku-5-5", "claude-opus-5-5", "claude-sonnet-5-5"], "the models offered: \(ids)")
    check(ClaudeModel.named("claude-opus-5-5").name == "Opus 5.5" && ClaudeModel.named("claude-sonnet-5-6").name == "Sonnet 5.6", "an answer keeps its model's name")

    // A saved choice moves on to the model that replaces it, once.
    let suite = "vastra-core-tests"
    guard let d = UserDefaults(suiteName: suite) else { check(false, "no defaults to test with"); return }
    func choice(_ saved: String?, again: String? = nil) -> String? {
        d.removePersistentDomain(forName: suite)
        if let s = saved { d.set(s, forKey: "model") }
        ClaudeModel.renewChoice(in: d, key: "model", done: "done")
        if let a = again {
            d.set(a, forKey: "model")
            ClaudeModel.renewChoice(in: d, key: "model", done: "done")
        }
        return d.string(forKey: "model")
    }
    check(choice("claude-opus-5-5") == "claude-opus-5-6" && choice("claude-sonnet-5-5") == "claude-sonnet-5-6", "a saved choice moves on")
    check(choice("claude-haiku-5-5") == "claude-haiku-5-5" && choice("claude-fable-5-2") == "claude-fable-5-2" && choice(nil) == nil, "a choice without a newer version stays")
    check(choice("claude-opus-5-5", again: "claude-opus-5-5") == "claude-opus-5-5", "going back to the older one sticks")
    d.removePersistentDomain(forName: suite)
}

// MARK: Saved data

func testModels() {
    // A file from an older or newer version (missing, odd and unknown fields) still opens.
    let old = #"{"version":1,"items":[{"code":"U1","category":"upper","name":"Shirt","formality":"x","future":true},{"code":"L2","category":"lower"},{"category":"sideways"}],"asks":[{"occasion":"Dinner","wornLook":3,"stage":"styling","status":"done"}],"checks":[{"occasion":"x","report":{"score":7.5,"headline":"Good","tweaks":[{"title":"Tuck"}]}}],"counters":{"upper":4},"later":{"a":1}}"#
    let d = try? JSONDecoder().decode(AppData.self, from: Data(old.utf8))
    check(d != nil, "tolerant decode")
    check(d?.items.count == 3 && d?.items.first?.name == "Shirt" && d?.items.first?.formality == 0, "items with odd fields: \(String(describing: d?.items.map { $0.code }))")
    check(d?.items.last?.category == .upper && d?.items.last?.code == "U0", "a piece with an unknown category")
    check(d?.asks.first?.stage == .styling && d?.asks.first?.status == .done && d?.asks.first?.wornLook == nil, "an occasion from an older version")
    check(d?.checks.first?.report?.tweaks.first?.title == "Tuck" && d?.checks.first?.report?.score == 7.5, "a report with missing fields")

    var data = d ?? AppData()
    check(data.nextCode(for: .upper) == "U5", "next code follows the counter")
    check(data.nextCode(for: .lower) == "L3", "next code follows the codes in use")
    check(data.nextCode(for: .footwear) == "F1", "first code")
    check(data.item(code: " u1 ")?.name == "Shirt", "find a piece by code")

    var a = AskSession()
    a.occasion = "Dinner at a made-up place"
    a.wornLook = UUID()
    a.photos = [VenuePhoto(label: "V1", file: "asks/x/v1.jpg", page: "https://www.example.com/p", title: "t")]
    data.asks = [a]
    let encoded = try? JSONEncoder().encode(data)
    let back = encoded.flatMap { try? JSONDecoder().decode(AppData.self, from: $0) }
    check(back == data, "saved data round trip")
    check(back?.asks.first?.photos.first?.host == "example.com", "photo source host")
    check(a.folder.hasPrefix("asks/") && MirrorCheck().photoFile.hasPrefix("checks/"), "file places")

    var p = StyleProfile()
    check(!p.hasLooks, "an empty profile has no read")
    p.skinTone = "medium"
    check(p.hasLooks, "a profile with a read")
    check(Category.parse("Chelsea boots") == .footwear && Category.parse("linen kurta") == .upper && Category.parse("watch") == .accessory, "categories from words")
    check(Category(code: "f3") == .footwear && Category(code: "") == nil, "category from a code")
}

// MARK: Catalogue and dates

func testCatalog() {
    let items = wardrobe()
    check(Catalog.sorted(items).map { $0.code } == ["U1", "U2", "L1", "F1", "A1"], "code order")
    let ten = WardrobeItem(code: "U10", category: .upper)
    check(Catalog.sorted(items + [ten]).map { $0.code }.prefix(3) == ["U1", "U2", "U10"], "U10 after U2")
    let u1 = items.first { $0.code == "U1" }!
    check(Catalog.line(u1) == "U1: Navy linen shirt · navy #1C2541 · smart casual", "line: \(Catalog.line(u1))")
    let u2 = items.first { $0.code == "U2" }!
    check(Catalog.line(u2).hasSuffix("not catalogued yet: read it from the picture"), "an untagged piece says so")
    check(Catalog.line(items.first { $0.code == "A1" }!).hasPrefix("A1: steel watch"), "a piece with no name uses its kind")
    let text = Catalog.text(items)
    check(text.contains("Upper wear (2):") && text.contains("Accessories (1):") && text.contains("  F1: Tan loafers"), "catalogue text")
    check(Catalog.text([]).contains("none yet"), "empty catalogue")

    check(Catalog.normalize("[u3]") == "U3" && Catalog.normalize("U 03.") == "U3" && Catalog.normalize("Q7") == nil && Catalog.normalize("U") == nil, "normalize codes")
    let segs = Catalog.segments("Wear [U1] with [l1] and [Z9].")
    check(segs.compactMap { $0.code } == ["U1", "L1"], "references: \(segs.map { $0.text })")
    check(segs.map { $0.text }.joined() == "Wear U1 with L1 and [Z9].", "plain text around them")
    check(Catalog.refs(in: "[U1], [U1] and [F1]") == ["U1", "F1"], "each reference once")

    // References shown by name, without saying the piece twice.
    let names = ["U2": "Navy linen shirt", "L1": "stone chinos", "A1": "steel watch, brown strap", "F1": "tan suede loafers",
                 "U3": "shirt with pocket", "U1": "white t-shirt"]
    func shown(_ s: String) -> String { Catalog.named(s, name: { names[$0] }).map { $0.text }.joined() }
    let cases: [(String, String)] = [
        ("Navy suits you, and the [L1] chinos keep it relaxed.", "Navy suits you, and the stone chinos keep it relaxed."),
        ("The [U2] shirt sits right.", "The navy linen shirt sits right."),
        ("Navy linen shirt [U2], stone chinos [L1], tan suede loafers [F1]", "Navy linen shirt, stone chinos, tan suede loafers"),
        ("Two rolls show the [A1] watch.", "Two rolls show the steel watch, brown strap."),
        ("Wear [U3] with the belt.", "Wear shirt with pocket with the belt."),
        ("[U1] t-shirt under it. [F1] loafer here", "White t-shirt under it. Tan suede loafers here"),
        ("your navy shirt [U2] and [L1]", "your navy linen shirt and stone chinos"),
        ("Wear [U9].", "Wear U9."),
    ]
    for (raw, want) in cases { check(shown(raw) == want, "shown: \(shown(raw)) | want: \(want)") }
    check(Catalog.named("[L1] and [U9]", name: { names[$0] }).map { $0.code } == ["L1", nil, "U9"], "codes kept on the named runs")

    // Saturday 19 December 2026, 3 PM in Bengaluru.
    let now = at(2026, 12, 19, 15)
    let cal = istCalendar()
    func when(_ s: String) -> Date? { Catalog.guessWhen(s, now: now, calendar: cal) }
    check(when("dinner tomorrow") == at(2026, 12, 20, 20, 30), "dinner tomorrow: \(String(describing: when("dinner tomorrow")))")
    check(when("Saturday 7 pm") == at(2026, 12, 19, 19), "Saturday 7 pm (today)")
    check(when("drinks next saturday") == at(2026, 12, 26, 20), "next Saturday")
    check(when("tonight") == at(2026, 12, 19, 20), "tonight")
    check(when("brunch") == at(2026, 12, 20, 11, 30), "brunch has passed: tomorrow")
    check(when("A date at Bier Library") == at(2026, 12, 19, 20), "a date: 8 PM")
    check(when("my cousin's sangeet on Saturday evening") == at(2026, 12, 19, 19, 30), "sangeet")
    check(when("office party at 19:30") == at(2026, 12, 19, 19, 30), "24-hour time")
    check(when("an update on the project") == nil, "no date in 'update'")
    check(when("nothing in particular") == nil, "nothing to go on")
    if let xmas = when("lunch at 1:30 pm on 25 Dec") {
        let c = cal.dateComponents([.month, .day, .hour, .minute], from: xmas)
        check(c.month == 12 && c.day == 25 && c.hour == 13 && c.minute == 30, "a date in the text: \(c)")
    } else {
        check(false, "a date in the text was not read")
    }

    check(Clock.ago(now.addingTimeInterval(-3600), now: now) == "today", "ago: today")
    check(Clock.ago(now.addingTimeInterval(-86_400), now: now) == "yesterday", "ago: yesterday")
    check(Clock.ago(now.addingTimeInterval(-4 * 86_400), now: now) == "4 days ago", "ago: days")
    check(Clock.ago(at(2026, 11, 2, 12), now: now) == "on 2 Nov", "ago: a date")
    check(Clock.long(at(2026, 12, 19, 20), zone: ist) == "Saturday 19 December 2026, 8:00 pm" || Clock.long(at(2026, 12, 19, 20), zone: ist) == "Saturday 19 December 2026, 8:00 PM", "long date: \(Clock.long(at(2026, 12, 19, 20), zone: ist))")
}

// MARK: JSON helpers and schemas

func testJSON() {
    check(J.object(in: #"{"a": 1}"#)?["a"] as? Int == 1, "plain JSON")
    check(J.str(J.object(in: "Sure!\n```json\n{\"a\": \"x\"}\n```\nEnjoy")?["a"]) == "x", "fenced JSON")
    check(J.str(J.object(in: #"Here: {"a": "brace } inside", "b": {"c": 2}} done"#)?["a"]) == "brace } inside", "balanced braces")
    check(J.object(in: "no json here") == nil, "no JSON")
    check(J.int("7") == 7 && J.num("x") == nil && J.bool("true") == true && J.strs(["a", 1, "", "b"] as [Any]) == ["a", "1", "b"], "loose readers")

    let node = JNode.obj([("z", .str("q\"uote\n")), ("a", .arr([.int(1), .num(2.5), .bool(false)]))])
    check(node.json == #"{"z":"q\"uote\n","a":[1,2.5,false]}"#, "ordered JSON: \(node.json)")
    for (name, schema) in [("venue", Prompts.venueSchema), ("ask", Prompts.askSchema), ("mirror", Prompts.mirrorSchema), ("tag", Prompts.tagSchema)] {
        let parsed = J.object(in: schema.json)
        check(parsed != nil, "\(name) schema is JSON")
        let problems = parsed.map { strictSchema($0) } ?? ["unreadable"]
        check(problems.isEmpty, "\(name) schema: \(problems)")
    }
    check(before("\"found\"", "\"sources\"", in: Prompts.venueSchema.json), "venue fields keep their order")
    check(before("\"read\"", "\"looks\"", in: Prompts.askSchema.json), "the read comes before the looks")
    check(before("\"tweaks\"", "\"score\"", in: Prompts.mirrorSchema.json), "the score comes after the analysis")
    // A list can stop after its first entry when the entries end in a long text: each ends in a short field.
    let ends = [Prompts.venueSchema, Prompts.askSchema, Prompts.mirrorSchema, Prompts.tagSchema].map { rowEnds($0) }
    check(ends == [["url"], ["hex", "vibe", "role", "item"], ["when", "code", "hex", "hex"], ["season", "hex"]], "the last field of each list entry: \(ends)")
}

// MARK: Reading answers

func testAnswers() {
    let items = wardrobe()
    let venue = Answers.venue(#"{"found":true,"name":"Made-up Cafe","branch":"","city":"Pune","openAtTime":"Yes","notes":["Stairs."," "],"sources":[{"title":"a","url":"https://example.com/a"},{"title":"dup","url":"https://example.com/a"},{"title":"bad","url":"javascript:x"}],"imageQuery":""}"#)
    check(venue?.openAtTime == "yes" && venue?.notes == ["Stairs."] && venue?.sources.count == 1, "venue cleaned: \(String(describing: venue))")
    check(venue?.imageQuery == "Made-up Cafe Pune interior", "an image query is made when missing: \(venue?.imageQuery ?? "")")
    check(Answers.venue("not json") == nil, "no venue from prose")

    let askText = #"""
    {"read":"Warm, dim room.","photosUsed":["v1","[V2]","V9"],"dressCode":"Smart casual","palette":[{"name":"navy","hex":"1f2a44"},{"name":"stone","hex":"nothex"},{"name":"Navy","hex":"#000080"},{"name":"","hex":"zz"}],
     "looks":[{"title":"","vibe":"easy","items":[{"code":"[u1]","role":"shirt","how":"tucked"},{"code":"U1","role":"again","how":""},{"code":"Z9","role":"ghost","how":""},{"code":"L1","role":"trousers","how":""}],"why":"","colorStory":"","styling":["Roll the sleeves."," "],"grooming":"","fitCheck":""},
              {"title":"Ghost look","items":[{"code":"Z1","role":"x","how":""}]}],
     "avoid":["Black head to toe."," "],"buy":[{"item":"","why":"x"},{"item":"Overshirt","why":"layer"}],"activityNote":""}
    """#
    let r = Answers.ask(askText, items: items, photoLabels: ["V1", "V2", "V3"])
    check(r?.photosUsed == ["V1", "V2"], "photos used: \(String(describing: r?.photosUsed))")
    check(r?.looks.count == 1 && r?.looks.first?.codes == ["U1", "L1"] && r?.looks.first?.title == "Look", "looks cleaned: \(String(describing: r?.looks.map { $0.codes }))")
    check(r?.looks.first?.styling == ["Roll the sleeves."], "empty styling lines dropped")
    check(r?.palette.map { $0.hex } == ["#1F2A44", "#B5AB98"], "palette: \(String(describing: r?.palette))")
    check(r?.palette.first?.name == "Navy", "names capitalised")
    check(r?.avoid == ["Black head to toe."] && r?.buy.map { $0.item } == ["Overshirt"], "avoid and buy cleaned")
    check(Answers.ask(#"{"read":"","looks":[],"buy":[]}"#, items: items, photoLabels: []) == nil, "an empty answer is not an answer")

    let mirrorText = #"{"me":{"skinHex":"b98a68","undertone":"warm"},"tweaks":[{"title":"Tuck it","area":"fit","impact":"high","when":"now"},{"title":" ","detail":"x"}],"swaps":[{"replace":"tee","code":"[u2]","with":"polo","why":""},{"replace":"belt","code":"Q7","with":"brown belt","why":""},{"replace":"","code":"","with":"","why":"nothing"}],"bestColors":[{"name":"olive","hex":""}],"working":["Good colour."," "],"headline":"Nearly there","score":8.25}"#
    let m = Answers.mirror(mirrorText, items: items)
    check(m.map { abs($0.score - 8.3) < 0.001 } == true, "score rounded: \(String(describing: m?.score))")
    check(m?.me.skinHex == "#B98A68" && m?.tweaks.count == 1 && m?.working == ["Good colour."], "report cleaned")
    check(m?.swaps.map { $0.code } == ["U2", ""], "swap codes checked: \(String(describing: m?.swaps))")
    check(m?.bestColors.first?.hex == "#6B6B2E", "a colour named without hex gets one")
    check(Answers.mirror(#"{"score":42,"headline":"x"}"#, items: [])?.score == 10, "score capped")

    let tags = Answers.tags(#"{"items":[{"index":1,"name":"oxford shirt","colors":[{"name":"Navy","hex":"nope"}],"formality":9,"warmth":-2},{"index":2,"name":"x"},"junk"]}"#)
    check(tags.count == 2 && tags[0].formality == 5 && tags[0].warmth == 0 && tags[0].colors.first?.hex == "#1C2541", "tags clamped: \(tags)")
    check(tags[safe: 1]?.index == 2 && tags[safe: 1]?.colors.isEmpty == true, "second piece")

    var profile = StyleProfile()
    profile.undertone = "cool"
    var report = MirrorReport()
    report.me.undertone = "warm"
    report.me.skinTone = "medium, wheatish"
    report.bestColors = [NamedColor(name: "Navy", hex: "#1C2541")]
    let learned = Answers.learn(profile, from: report, date: at(2026, 12, 18, 20), overwrite: false)
    check(learned.undertone == "cool" && learned.skinTone == "medium, wheatish" && learned.bestColors.count == 1, "learning keeps what was set")
    check(learned.learnedFrom == "your mirror check of 18 Dec 2026", "learned from: \(learned.learnedFrom)")
    check(Answers.learn(profile, from: report, date: Date(), overwrite: true).undertone == "warm", "overwrite when asked")
}

// MARK: Venue pictures and the weather

func testBing() {
    let html = """
    <div><a class="iusc" style="x" m="{&quot;murl&quot;:&quot;https://img.example.com/a.jpg&quot;,&quot;turl&quot;:&quot;https://tse1.mm.bing.net/th?id=1&amp;pid=Api&quot;,&quot;purl&quot;:&quot;https://www.example.com/place&quot;,&quot;t&quot;:&quot;Rock &amp;amp; Roll&#39;s bar&quot;}" mad="{}" href="/images/search?view=detailV2&amp;expw=1200&amp;exph=800">x</a></div>
    <div><a class="iusc" m="{&quot;murl&quot;:&quot;https://img.example.com/a.jpg&quot;}" href="/x">dup</a></div>
    <div><a class="iusc" m="{&quot;murl&quot;:&quot;ftp://bad&quot;,&quot;turl&quot;:&quot;&quot;}" href="/x">bad</a></div>
    <div><a class="iusc" m="{broken" href="/x">broken</a></div>
    <div><a class="iusc" m="{&quot;turl&quot;:&quot;https://tse2.mm.bing.net/th?id=2&quot;,&quot;desc&quot;:&quot;Only a thumb&quot;}" href="/x">thumb</a></div>
    """
    let hits = BingImages.parse(html)
    check(hits.count == 2, "hits: \(hits.count)")
    check(hits.first?.image == "https://img.example.com/a.jpg" && hits.first?.thumb == "https://tse1.mm.bing.net/th?id=1&pid=Api", "first hit: \(String(describing: hits.first))")
    check(hits.first?.title == "Rock & Roll's bar" && hits.first?.width == 1200 && hits.first?.height == 800, "title and size")
    check(hits.last?.image == "" && hits.last?.title == "Only a thumb", "a hit with only a thumbnail")
    check(BingImages.parse("<html>nothing</html>").isEmpty, "a page without results")

    // Only results that name the venue are its pictures.
    check(BingImages.nameWords("The Bier Library") == ["bier", "library"], "name words: \(BingImages.nameWords("The Bier Library"))")
    check(BingImages.nameWords("Café Noir & Bar") == ["noir"], "generic words left out: \(BingImages.nameWords("Café Noir & Bar"))")
    check(BingImages.nameWords("The Pub") == ["pub"], "a name of generic words keeps them")
    func hit(_ title: String, _ page: String) -> ImageHit { ImageHit(image: "https://img.example.com/\(title.count).jpg", thumb: "", page: page, title: title) }
    let mixed = [hit("Bier Library, Koramangala | Zomato", "https://www.zomato.com/bangalore/bier-library-koramangala"),
                 hit("Inside the taproom", "https://www.instagram.com/p/bierlibrary"),
                 hit("Giant panda behaviour", "https://example.net/pandas"),
                 hit("Library interior design ideas", "https://example.com/libraries"),
                 hit("Café Noir menu", "https://cafe-noir.example.com")]
    check(BingImages.naming(mixed, venue: "Bier Library").map { $0.title } == ["Bier Library, Koramangala | Zomato", "Inside the taproom"], "named: \(BingImages.naming(mixed, venue: "Bier Library").map { $0.title })")
    check(BingImages.naming(mixed, venue: "Cafe Noir").map { $0.title } == ["Café Noir menu"], "accents folded")
    check(BingImages.naming(mixed, venue: "").isEmpty, "no name: nothing can be trusted")
    let url = BingImages.searchURL("Bier Library Koramangala interior")?.absoluteString ?? ""
    check(url.hasPrefix("https://www.bing.com/images/search?q=Bier%20Library%20Koramangala%20interior") && url.contains("form=HDRSC2"), "search address: \(url)")
    check(BingImages.entities("a &lt;b&gt; &#x27;c&#39; &amp;amp; &unknown;") == "a <b> 'c' &amp; &unknown;", "entities: \(BingImages.entities("a &lt;b&gt; &#x27;c&#39; &amp;amp; &unknown;"))")
}

func testWeather() {
    let rise = at(2026, 12, 19, 6, 38), set = at(2026, 12, 19, 18, 5)
    func light(_ h: Int, _ m: Int) -> String { Weather.light(at: at(2026, 12, 19, h, m), sunrise: rise, sunset: set, zone: ist) }
    check(light(5, 0) == "before sunrise", "before sunrise")
    check(light(7, 0) == "early morning light", "early morning")
    check(light(12, 0) == "midday sun", "midday")
    check(light(16, 0) == "daylight", "daylight")
    check(light(17, 30) == "golden hour" && light(18, 20) == "golden hour", "golden hour")
    check(light(18, 30) == "after dark", "after dark")
    check(Weather.light(at: Date(), sunrise: nil, sunset: nil) == "", "no sun times")
    check(Weather.roughLight(at: at(2026, 12, 19, 21), zone: ist) == "after dark" && Weather.roughLight(at: at(2026, 12, 19, 13), zone: ist) == "midday sun", "rough light")
    check(Weather.condition(0) == "Clear" && Weather.condition(63) == "Rain" && Weather.condition(1234) == "Fair", "conditions")
    check(Weather.symbol(0, night: true) == "moon.stars.fill" && Weather.symbol(95, night: false) == "cloud.bolt.rain.fill", "symbols")

    var times: [String] = [], temps: [Double] = []
    for h in 0..<48 {
        let d = at(2026, 12, 19, 0).addingTimeInterval(Double(h) * 3600)
        times.append(Clock.format(d, "yyyy-MM-dd'T'HH:mm", zone: ist))
        temps.append(Double(15 + h % 24))
    }
    let json: [String: Any] = [
        "timezone": "Asia/Kolkata", "utc_offset_seconds": 19800,
        "hourly": ["time": times, "temperature_2m": temps, "apparent_temperature": temps.map { $0 + 3 },
                   "relative_humidity_2m": times.map { _ in 70 }, "precipitation_probability": times.map { _ in 40 },
                   "weather_code": times.map { _ in 61 }, "wind_speed_10m": times.map { _ in 12.0 }] as [String: Any],
        "daily": ["time": ["2026-12-19", "2026-12-20"], "sunrise": ["2026-12-19T06:38", "2026-12-20T06:39"],
                  "sunset": ["2026-12-19T18:05", "2026-12-20T18:06"]] as [String: Any],
    ]
    let note = Weather.parse(json, at: at(2026, 12, 20, 20, 10), place: "Bengaluru")
    check(note?.tempC == 35 && note?.feelsC == 38 && note?.humidity == 70 && note?.rainChance == 40, "the hour nearest the time: \(String(describing: note))")
    check(note?.light == "after dark" && note?.zone == "Asia/Kolkata" && note?.sunset == at(2026, 12, 20, 18, 6), "light and sunset")
    check(note?.short == "35° · feels 38° · light rain · 40% rain", "short: \(note?.short ?? "")")
    check(note?.lightLine == "After dark (sunset 6:06 pm)" || note?.lightLine == "After dark (sunset 6:06 PM)", "light line: \(note?.lightLine ?? "")")
    check(note?.promptLine.contains("Bengaluru") == true && note?.promptLine.contains("35 °C") == true, "prompt line: \(note?.promptLine ?? "")")
    check(Weather.parse(json, at: at(2027, 1, 30, 12), place: "x") == nil, "beyond the forecast")
}

// MARK: Prompts

func testPrompts() {
    let items = wardrobe()
    check(Prompts.system.contains("stylist") && Prompts.system.count > 800, "system prompt")
    let research = Prompts.research(occasion: "A date at Bier Library", activity: "Dinner", when: at(2026, 12, 20, 20), city: "Bengaluru")
    check(research.contains("Their city: Bengaluru") && research.contains("Activity: Dinner") && research.contains("\"A date at Bier Library\""), "research prompt")

    var venue = VenueBrief()
    venue.found = true
    venue.name = "Made-up Brewpub"
    venue.city = "Bengaluru"
    venue.lighting = "warm and low"
    venue.openAtTime = "no"
    venue.hoursNote = "Opens at 6 PM."
    let vt = Prompts.venueText(venue)
    check(vt.contains("Lighting: warm and low") && vt.contains("it may be closed at that time. Opens at 6 PM."), "venue text: \(vt)")
    check(Prompts.venueText(VenueBrief()).hasPrefix("No particular venue"), "no venue")

    let photos: [(Prompts.VenuePhotoLabel, String)] = [
        (Prompts.VenuePhotoLabel(label: "V1", host: "example.com", title: "Inside", mine: false), "asks/a/v1.jpg"),
        (Prompts.VenuePhotoLabel(label: "V2", host: "", title: "", mine: true), "asks/a/own1.jpg"),
    ]
    var cards: [String: String] = [:]
    for i in items { cards[i.code] = "cards/\(i.code).jpg" }
    let blocks = Prompts.styling(occasion: "A date", activity: "", when: at(2026, 12, 20, 20), weather: nil, venue: venue,
                                 photos: photos, query: "Made-up Brewpub interior", profile: StyleProfile(), reference: "me/reference.jpg",
                                 items: items, thumbs: cards, now: at(2026, 12, 19, 15))
    let texts = blocks.filter { $0.file.isEmpty }.map { $0.text }.joined(separator: "\n")
    let files = blocks.compactMap { $0.file.isEmpty ? nil : $0.file }
    check(files == ["asks/a/v1.jpg", "asks/a/own1.jpg", "me/reference.jpg", "cards/U1.jpg", "cards/U2.jpg", "cards/L1.jpg", "cards/F1.jpg", "cards/A1.jpg"], "pictures in order: \(files)")
    check(texts.contains("V1 (example.com: Inside)") && texts.contains("V2 (the owner's photo)") && texts.contains("V2 were added by the owner"), "venue photo labels")
    check(texts.contains("Light at that hour, roughly: after dark"), "rough light without a forecast")
    check(texts.contains("Catalogue:\nUpper wear (2):") && texts.contains("TASK: OCCASION STYLING"), "catalogue in the request")
    // Text next to text is joined: no two text blocks in a row.
    var lastWasText = false, doubled = false
    for b in blocks { let t = b.file.isEmpty; if t && lastWasText { doubled = true }; lastWasText = t }
    check(!doubled, "neighbouring text joined")
    check(blocks.contains { $0.text.hasSuffix("R") || $0.text.hasSuffix("\nR") }, "the reference photo is labelled R")

    var ctx = Prompts.MirrorContext()
    ctx.now = at(2026, 12, 19, 19, 40)
    ctx.taken = at(2026, 12, 19, 19, 35)
    ctx.planned = ["U1", "L1"]
    ctx.lookTitle = "Warm navy"
    let mb = Prompts.mirror(ctx, photo: "checks/c.jpg", face: "checks/c-face.jpg", profile: StyleProfile(), items: items, thumbs: cards)
    let mtext = mb.filter { $0.file.isEmpty }.map { $0.text }.joined(separator: "\n")
    check(mb.compactMap { $0.file.isEmpty ? nil : $0.file }.prefix(2) == ["checks/c.jpg", "checks/c-face.jpg"], "mirror photo and face first")
    check(mtext.contains("Image M2 is a closer crop") && mtext.contains("planned as [U1], [L1]") && mtext.contains("(\"Warm navy\")"), "mirror request text")
    check(!mtext.contains("The photo was taken"), "a photo taken just now needs no time")
    check(Prompts.mirrorFollowUp("Blazer?").contains("plain text") && Prompts.askFollowUp("More casual?").contains("same JSON format"), "follow-ups")

    let tb = Prompts.tagging([(index: 1, category: .upper, file: "t1"), (index: 2, category: .footwear, file: "t2")])
    let ttext = tb.filter { $0.file.isEmpty }.map { $0.text }.joined(separator: "\n")
    check(ttext.contains("Item 1 (filed under Upper wear)") && ttext.contains("Item 2 (filed under Footwear)") && tb.filter { !$0.file.isEmpty }.count == 2, "tagging request")

    let worn = items.map { i -> WardrobeItem in var j = i; if j.code == "U1" { j.lastWorn = at(2026, 12, 18, 20); j.worn = 1 }; return j }
    check(Prompts.recentlyWorn(worn, now: at(2026, 12, 19, 15)) == "[U1] yesterday", "recently worn: \(Prompts.recentlyWorn(worn, now: at(2026, 12, 19, 15)))")
}

// MARK: Palettes, estimates, pictures

func testPalettes() {
    check(Palette.all.count == 8 && Set(Palette.all.map { $0.id }).count == 8, "eight palettes")
    check(Palette.named("nope").id == Palette.defaultID && Palette.named("jade").name == "Jade", "palette by id")
    for p in Palette.all {
        let all = [p.bg, p.surface, p.raised, p.soft, p.text, p.accent, p.accent2, p.glowA, p.glowB] + p.swatches
        check(all.allSatisfy { RGB(hex: $0) != nil }, "\(p.id): every colour is a colour")
        check(p.swatches.count == 6, "\(p.id): six swatches")
        check(p.worstContrast >= 4.5, "\(p.id): contrast \(String(format: "%.2f", p.worstContrast))")
    }
}

func testEstimate() {
    let ask = Estimate.ask(items: 15, model: ClaudeModel.default)
    let mirror = Estimate.mirror(items: 15, model: ClaudeModel.default)
    let tag = Estimate.tagging(items: 6, model: ClaudeModel.default) / 6
    check(ask > 0.2 && ask < 0.5, "occasion estimate \(ask)")
    check(mirror > 0.1 && mirror < 0.3, "mirror estimate \(mirror)")
    check(tag > 0.003 && tag < 0.012, "cataloguing estimate per piece \(tag)")
    check(Estimate.ask(items: 15, model: "claude-haiku-5-5") < ask / 4, "Haiku is cheaper")
    check(Estimate.dollars(0.004) == "under $0.01" && Estimate.dollars(0.256) == "$0.26", "dollars")
    for (id, dollars) in [("claude-opus-5-6", 29.23), ("claude-opus-5-5", 29.23), ("claude-sonnet-5-6", 14.63), ("claude-sonnet-5-5", 14.63)] {
        let cost = ClaudeModel.cost(model: id, input: 1_000_000, output: 1_000_000, cacheRead: 1_000_000, cacheWrite: 1_000_000, searches: 3)
        check(abs(cost - dollars) < 0.0001, "\(id): cost per million \(cost)")
    }
    check(abs(ClaudeModel.cost(model: "claude-fable-5-2", input: 1_000_000, output: 0, cacheRead: 0, cacheWrite: 0, searches: 0) - 8) < 0.0001, "Fable price")
    check(ClaudeModel.named("nope").id == ClaudeModel.default, "unknown model")
    let bar = [0.0, 10, 50, 100, 200, 1000].map { Estimate.progress(after: $0, expected: 100) }
    check(bar[0] == 0 && zip(bar, bar.dropFirst()).allSatisfy { $0 < $1 } && bar[3] > 0.75 && bar[5] < 1, "the bar always moves on and never says finished: \(bar)")
}

func testImages() {
    let red = picture(300, 200, RGB(hex: "#C21E2C")!)
    check(ImageOps.size(red).map { $0.w == 300 && $0.h == 200 } == true, "size of a JPEG")
    if let img = ImageOps.upright(red, maxEdge: 120) {
        check(max(img.width, img.height) == 120, "scaled on reading: \(img.width)x\(img.height)")
        check(ImageOps.colors(img).first?.name == "Red", "main colour: \(ImageOps.colors(img))")
    } else {
        check(false, "the JPEG could not be read")
    }
    let prepared = ImageOps.prepared(red, maxEdge: 100)
    check(prepared.flatMap { ImageOps.size($0) }.map { $0.w == 100 && ($0.h == 66 || $0.h == 67) } == true, "prepared: \(String(describing: prepared.flatMap { ImageOps.size($0) }))")
    check(ImageOps.prepared(Data("not a picture".utf8), maxEdge: 100) == nil, "not a picture")

    // A cut-out: transparent, with a solid block 50..149 across and 20..59 down from the top.
    if let ctx = ImageOps.context(width: 200, height: 100) {
        ctx.setFillColor(red: 0.11, green: 0.15, blue: 0.25, alpha: 1)
        ctx.fill(CGRect(x: 50, y: 40, width: 100, height: 40))
        if let img = ctx.makeImage() {
            check(ImageOps.hasAlpha(img), "a cut-out has transparency")
            let b = ImageOps.opaqueBounds(img)
            check(b.map { abs($0.minX - 50) < 1 && abs($0.minY - 20) < 1 && abs($0.width - 100) < 1 && abs($0.height - 40) < 1 } == true, "visible part: \(String(describing: b))")
            check(ImageOps.colors(img).first?.name == "Navy", "a cut-out's colour ignores the background: \(ImageOps.colors(img))")
            let flat = ImageOps.flattened(img, padding: 0.1)
            let corner = flat.flatMap { ImageOps.pixels($0, maxEdge: 240) }
            check(flat?.width == 240 && flat?.height == 140 && corner.map { $0.bytes[3] == 255 && $0.bytes[0] > 220 } == true, "flattened onto light grey with a margin")
            check(ImageOps.crop(img, CGRect(x: 0, y: 0, width: 4, height: 4)) == nil && ImageOps.crop(img, CGRect(x: 10, y: 10, width: 50, height: 30))?.width == 50, "crop")
            check(ImageOps.png(img).map { $0.count > 100 } == true, "PNG")
        }
    }
    check(ColorName.name(RGB(hex: "#1D2642")!) == "Navy" && ColorName.name(RGB(hex: "#F7F7F5")!) == "White", "colour names")

    // An iPhone's photos are in Display P3. What is kept and sent is sRGB, and it is the same colour.
    let p3 = CGColorSpace(name: CGColorSpace.displayP3)!
    let skin = CGColor(colorSpace: p3, components: [0.74, 0.52, 0.40, 1])!
    if let ctx = CGContext(data: nil, width: 160, height: 120, bitsPerComponent: 8, bytesPerRow: 640, space: p3,
                           bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue),
       let want = skin.converted(to: ImageOps.sRGB, intent: .defaultIntent, options: nil)?.components {
        ctx.setFillColor(skin)
        ctx.fill(CGRect(x: 0, y: 0, width: 160, height: 120))
        let space = { (i: CGImage?) -> String in (i?.colorSpace?.name as String?) ?? "none" }
        let photo = ctx.makeImage().flatMap { ImageOps.encode($0, type: "public.jpeg", quality: 0.95) } ?? Data()
        check(space(ImageOps.upright(photo, maxEdge: 160)) == CGColorSpace.displayP3 as String, "the test photo is in Display P3")
        for edge in [160, 100] {
            let kept = ImageOps.prepared(photo, maxEdge: edge, quality: 0.95).flatMap { ImageOps.upright($0, maxEdge: edge) }
            check(space(kept) == CGColorSpace.sRGB as String, "kept in sRGB at \(edge): \(space(kept))")
            let got = kept.flatMap { ImageOps.pixels($0, maxEdge: 8) }.map { $0.bytes.prefix(3).map { Double($0) } } ?? []
            check(got.count == 3 && zip(got, want).allSatisfy { abs($0 - Double($1) * 255) <= 4 }, "the same colour at \(edge): \(got) for \(want.map { Double($0) * 255 })")
        }
    } else {
        check(false, "no Display P3 picture could be made")
    }
}

// MARK: A stream's pieces, gathered

func testGather() async {
    let queue = DispatchQueue(label: "gather")
    var handed: [StreamGather.Pieces] = []
    let g = StreamGather(every: 0.05, queue: queue) { handed.append($0) }
    for i in 0..<200 {
        g.take(.thinking("a"))
        g.take(.text("bcd"))
        if i == 100 { g.take(.search("q")) }
        if i % 20 == 0 { try? await Task.sleep(nanoseconds: 10_000_000) }
    }
    g.take(.title("Reading the light."))
    g.take(.title("Checking the hem."))
    try? await Task.sleep(nanoseconds: 400_000_000)
    let got = queue.sync { handed }
    check(got.last(where: { !$0.title.isEmpty })?.title == "Checking the hem.", "the newest title takes the place of the one before")
    check(got.map { $0.notes.count }.reduce(0, +) == 200 && got.map { $0.written }.reduce(0, +) == 600 && got.flatMap { $0.searches } == ["q"], "nothing of a stream is lost")
    check(got.count >= 1 && got.count <= 12, "401 pieces handed on in \(got.count) goes")
}

// MARK: The API client, offline

func testClient() {
    check(ClaudeKey.clean("  sk-ant-api03-abcdefghijklmnopqrstuvwxyz \n") == "sk-ant-api03-abcdefghijklmnopqrstuvwxyz", "key from a paste")
    check(ClaudeKey.clean("key: sk-ant-api03-abc\ndefghijklmnopqrstu") == "sk-ant-api03-abcdefghijklmnopqrstu", "key split over lines")
    check(ClaudeKey.clean("hello") == nil && ClaudeKey.clean("sk-ant-x") == nil, "not a key")
    check(ClaudeKey.kind("sk-ant-api03-x") == "Anthropic API key" && ClaudeKey.kind("sk-ant-oat01-x").contains("subscription") && ClaudeKey.kind("abc") == "not an Anthropic key", "key kinds")

    var cfg = ClaudeConfig(key: "sk-ant-api03-made-up")
    cfg.city = "Bengaluru"
    cfg.timeZone = "Asia/Kolkata"
    let c = ClaudeClient(config: cfg)
    let ask = ClaudeAsk(system: "sys", messages: [["role": "user", "content": "hi"]], effort: "medium", schema: Prompts.venueSchema, search: true)
    let shape = c.firstShape(search: true, live: false)
    check(shape == ClaudeClient.Shape(fallbacks: true, format: true, search: .dynamic, notes: .off), "first try for Opus")
    let text = c.body(ask, messages: ask.messages, shape: shape, stream: false, container: nil).flatMap { String(data: $0, encoding: .utf8) } ?? ""
    let o = J.object(in: text) ?? [:]
    check(!text.contains("__VASTRA_SCHEMA__") && before("\"found\"", "\"sources\"", in: text), "the ordered schema is in place")
    let fmt = J.dict(J.dict(o["output_config"])["format"])
    check(J.str(fmt["type"]) == "json_schema" && strictSchema(J.dict(fmt["schema"])).isEmpty, "format")
    check(J.str(J.dict(o["output_config"])["effort"]) == "medium" && J.str(o["fallbacks"]) == "default", "effort and fallbacks")
    check(o["thinking"] == nil, "no notes asked for when there is no screen to show them on")
    check(o["temperature"] == nil && o["top_p"] == nil && o["stream"] == nil, "no sampling settings, not streamed")
    let tool = J.dicts(o["tools"]).first ?? [:]
    let place = J.dict(tool["user_location"])
    check(J.str(tool["type"]) == "web_search_20260318" && J.int(tool["max_uses"]) == 5 && J.str(place["city"]) == "Bengaluru" && J.str(place["country"]) == "IN" && J.str(place["timezone"]) == "Asia/Kolkata", "search tool: \(tool)")
    check(J.str(J.dicts(o["system"]).first?["text"]) == "sys" && J.dict(J.dicts(o["system"]).first?["cache_control"])["type"] as? String == "ephemeral", "system prompt cached")
    let again = c.body(ask, messages: ask.messages, shape: shape, stream: false, container: nil)
    check(again.flatMap { String(data: $0, encoding: .utf8) } == text, "the same request is the same bytes")

    // Streamed: titles from the 5.6 models, whose summaries come too late to show; summaries from the others.
    func betas(_ client: ClaudeClient, _ shape: ClaudeClient.Shape?) -> String? {
        client.request(path: "/v1/messages", method: "POST", shape: shape, timeout: 5).value(forHTTPHeaderField: "anthropic-beta")
    }
    func thinking(_ client: ClaudeClient, _ shape: ClaudeClient.Shape) -> [String] {
        let sent = client.body(ask, messages: ask.messages, shape: shape, stream: true, container: nil)
        let t = J.dict(sent.flatMap { J.whole(String(data: $0, encoding: .utf8) ?? "") }?["thinking"])
        return [J.str(t["type"]), J.str(t["display"])]
    }
    let shown: [(String, ClaudeClient.Notes, String)] = [
        ("claude-opus-5-6", .titles, "titles"), ("claude-sonnet-5-6", .titles, "titles"),
        ("claude-opus-5-5", .summaries, "summarized"), ("claude-fable-5-2", .summaries, "summarized"),
    ]
    for (id, notes, display) in shown {
        var one = cfg
        one.model = id
        let client = ClaudeClient(config: one)
        let live = client.firstShape(search: false, live: true)
        check(live == ClaudeClient.Shape(fallbacks: true, format: true, search: .none, notes: notes), "\(id): first try for a streamed answer")
        check(thinking(client, live) == ["adaptive", display], "\(id): thinking \(thinking(client, live))")
        let both = "server-side-fallback-2026-07-01,thinking-display-titles-2026-12-01"
        check(betas(client, live) == (notes == .titles ? both : "server-side-fallback-2026-07-01"), "\(id): betas \(betas(client, live) ?? "none")")
    }
    check(betas(c, shape) == "server-side-fallback-2026-07-01" && betas(c, nil) == nil, "betas only for what is sent")

    let plain = ClaudeClient.Shape(fallbacks: false, format: false, search: .none, notes: .off)
    let ptext = c.body(ask, messages: ask.messages, shape: plain, stream: true, container: "container_1").flatMap { String(data: $0, encoding: .utf8) } ?? ""
    let po = J.object(in: ptext) ?? [:]
    check(po["tools"] == nil && po["fallbacks"] == nil && po["thinking"] == nil && J.dict(po["output_config"])["format"] == nil, "parts dropped")
    check(J.bool(po["stream"]) == true && J.str(po["container"]) == "container_1", "stream and container")

    var haiku = cfg
    haiku.model = "claude-haiku-5-5"
    check(ClaudeClient(config: haiku).firstShape(search: true, live: false) == ClaudeClient.Shape(fallbacks: false, format: true, search: .basic, notes: .off), "first try for Haiku")
    check(c.firstShape(search: false, live: false).search == .none, "no search when not wanted")

    var s = ClaudeClient.Shape(fallbacks: true, format: true, search: .dynamic, notes: .titles)
    if let n = s.next(after: "fallbacks: Extra inputs are not permitted") { s = n } else { check(false, "fallbacks are dropped") }
    check(!s.fallbacks && s.format && s.notes == .titles, "only fallbacks dropped")
    if let n = s.next(after: "Unexpected value(s) `thinking-display-titles-2026-12-01` for the `anthropic-beta` header") { s = n } else { check(false, "titles are dropped") }
    check(s.notes == .summaries && s.format, "summaries instead of titles")
    if let n = s.next(after: "thinking.display: Extra inputs are not permitted") { s = n } else { check(false, "summaries are dropped") }
    check(s.notes == .off && s.format, "then no notes")
    if let n = s.next(after: "output_config.format: structured outputs cannot be combined with citations") { s = n } else { check(false, "format is dropped") }
    check(!s.format && s.search == .dynamic, "format dropped")
    if let n = s.next(after: "tools.0: web search is not enabled for this organization (web_search)") { s = n }
    check(s.search == .basic, "the older search tool next")
    if let n = s.next(after: "tools.0: web search is not enabled for this organization (web_search)") { s = n }
    check(s.search == .none, "then no search")
    check(s.next(after: "tools.0: still no") == nil && s.next(after: "messages: roles must alternate") == nil, "nothing left to drop")

    let blocks: [[String: Any]] = [["type": "text", "text": "Let me look."], ["type": "server_tool_use", "name": "web_search"],
                                   ["type": "web_search_tool_result"], ["type": "text", "text": "{\"a\":"], ["type": "text", "text": "1}"]]
    check(ClaudeClient.finalText(blocks) == "{\"a\":1}", "the answer after the searches")
    check(ClaudeClient.finalText([["type": "text", "text": "only"]]) == "only", "an answer without searches")
    check(ClaudeClient.finalText(blocks, structured: true) == "{\"a\":1}", "a structured answer in two pieces")
    let begun: [[String: Any]] = [["type": "text", "text": "{\"a\":"], ["type": "text", "text": "{\"a\":2}"], ["type": "text", "text": " "]]
    check(ClaudeClient.finalText(begun, structured: true) == "{\"a\":2}", "a start that was given up is left out")

    func verdict(_ text: String, _ stop: String, structured: Bool) -> ClaudeError? {
        var r = ClaudeReply()
        r.text = text
        r.stop = stop
        do { try r.check(structured: structured) } catch { return error as? ClaudeError }
        return nil
    }
    check(verdict("{\"a\":1}", "end_turn", structured: true) == nil && verdict("Yes.", "end_turn", structured: false) == nil, "whole answers pass")
    check(verdict("{\"a\":", "max_tokens", structured: true) == .cutOff && verdict("{\"a\":", "", structured: true) == .cutOff, "half a structured answer is cut off")
    check(verdict("Yes, the bla", "max_tokens", structured: false) == nil && verdict(" ", "max_tokens", structured: false) == .cutOff, "half a sentence can still be read")
    check(verdict("", "end_turn", structured: true) == .badResponse("empty answer (end_turn)"), "an empty answer")
    check(ClaudeClient.message(of: ["error": ["message": "boom"]], code: 500) == "boom" && ClaudeClient.message(of: [:], code: 502) == "HTTP 502", "error messages")
    check(ClaudeError.http(401, "x").localizedDescription.contains("did not accept the key") && ClaudeError.http(400, "Your credit balance is too low").localizedDescription.contains("out of credit"), "errors said plainly")

    var r = StreamReader(model: "claude-opus-5-5")
    let lines = [
        "event: message_start",
        #"data: {"type":"message_start","message":{"model":"claude-opus-5-5","usage":{"input_tokens":100,"cache_read_input_tokens":40,"output_tokens":1}}}"#,
        #"data: {"type":"content_block_start","index":0,"content_block":{"type":"thinking","thinking":""}}"#,
        #"data: {"type":"content_block_delta","index":0,"delta":{"type":"thinking_delta","thinking":"Warm light."}}"#,
        #"data: {"type":"content_block_start","index":1,"content_block":{"type":"server_tool_use","id":"s1","name":"web_search"}}"#,
        #"data: {"type":"content_block_delta","index":1,"delta":{"type":"input_json_delta","partial_json":"{\"query\": \"copper"}}"#,
        #"data: {"type":"content_block_delta","index":1,"delta":{"type":"input_json_delta","partial_json":" hop\"}"}}"#,
        #"data: {"type":"content_block_stop","index":1}"#,
        "",
        #"data: {"type":"content_block_start","index":2,"content_block":{"type":"text","text":""}}"#,
        #"data: {"type":"content_block_delta","index":2,"delta":{"type":"text_delta","text":"{\"ok\":"}}"#,
        #"data: {"type":"content_block_delta","index":2,"delta":{"type":"text_delta","text":"true}"}}"#,
        #"data: {"type":"message_delta","delta":{"stop_reason":"end_turn"},"usage":{"output_tokens":321}}"#,
        #"data: {"type":"message_stop"}"#,
    ]
    var events: [StreamEvent] = []
    for l in lines { if let e = r.take(line: l) { events.append(e) } }
    check(events == [.thinking("Warm light."), .search("copper hop"), .text("{\"ok\":"), .text("true}")], "stream events: \(events)")
    check(r.reply.text == "{\"ok\":true}" && r.reply.queries == ["copper hop"] && r.finished, "stream answer")
    check(r.reply.input == 100 && r.reply.cacheRead == 40 && r.reply.output == 321 && r.reply.stop == "end_turn", "stream counts")
    var t = StreamReader(model: "claude-opus-5-6", titles: true)
    let titles = ["Reading the light.\\n", "", "Checking the hem.\\n"].compactMap {
        t.take(line: #"data: {"type":"content_block_delta","index":0,"delta":{"type":"thinking_delta","thinking":""# + $0 + #""}}"#)
    }
    check(titles == [.title("Reading the light."), .title("Checking the hem.")], "titles, each whole: \(titles)")
    var e = StreamReader(model: "m")
    _ = e.take(line: #"data: {"type":"error","error":{"type":"overloaded_error","message":"Overloaded"}}"#)
    check(e.finished && e.error?.type == "overloaded_error", "an error in the stream")
}

// MARK: The API client and the web lookups, against tests/mock_api.py

func client(_ base: String, _ scenario: String, model: String = ClaudeModel.default, workspace: String = "") -> ClaudeClient {
    var cfg = ClaudeConfig(key: "sk-ant-test-0000-" + scenario)
    cfg.base = base
    cfg.model = model
    cfg.city = "Bengaluru"
    cfg.workspace = workspace
    var c = ClaudeClient(config: cfg)
    c.pause = { _ in 0 }
    return c
}

func research() -> ClaudeAsk {
    let text = Prompts.research(occasion: "A date at The Copper Hop", activity: "", when: at(2026, 12, 20, 20), city: "Bengaluru")
    return ClaudeAsk(system: Prompts.system, messages: [["role": "user", "content": text]], effort: "medium",
                     schema: Prompts.venueSchema, search: true)
}

func styling(_ pic: Data) -> (ClaudeAsk, [SentBlock]) {
    let items = wardrobe()
    var files: [String: Data] = [:]
    var cards: [String: String] = [:]
    for i in items { cards[i.code] = "card-\(i.code)"; files["card-\(i.code)"] = pic }
    files["v1"] = pic
    files["v2"] = pic
    let photos: [(Prompts.VenuePhotoLabel, String)] = [
        (Prompts.VenuePhotoLabel(label: "V1", host: "example.com", title: "Inside", mine: false), "v1"),
        (Prompts.VenuePhotoLabel(label: "V2", host: "example.com", title: "Terrace", mine: false), "v2"),
    ]
    var venue = VenueBrief()
    venue.found = true
    venue.name = "The Copper Hop"
    let blocks = Prompts.styling(occasion: "A date", activity: "Dinner", when: at(2026, 12, 20, 20), weather: nil, venue: venue,
                                 photos: photos, query: "q", profile: StyleProfile(), reference: nil, items: items, thumbs: cards)
    let ask = ClaudeAsk(system: Prompts.system, messages: [["role": "user", "content": content(blocks, files: files)]],
                        effort: "high", schema: Prompts.askSchema, maxTokens: 32000)
    return (ask, blocks)
}

func mirror(_ pic: Data) -> ClaudeAsk {
    let items = wardrobe()
    var files: [String: Data] = ["m": pic, "f": pic]
    var cards: [String: String] = [:]
    for i in items { cards[i.code] = "card-\(i.code)"; files["card-\(i.code)"] = pic }
    let blocks = Prompts.mirror(Prompts.MirrorContext(), photo: "m", face: "f", profile: StyleProfile(), items: items, thumbs: cards)
    return ClaudeAsk(system: Prompts.system, messages: [["role": "user", "content": content(blocks, files: files)]],
                     effort: "high", schema: Prompts.mirrorSchema, maxTokens: 32000)
}

func send(_ c: ClaudeClient, _ ask: ClaudeAsk) async -> Result<ClaudeReply, ClaudeError> {
    do { return .success(try await c.send(ask)) } catch let e as ClaudeError { return .failure(e) } catch { return .failure(.network("\(error)")) }
}

func stream(_ c: ClaudeClient, _ ask: ClaudeAsk) async -> (Result<ClaudeReply, ClaudeError>, [StreamEvent]) {
    final class Box: @unchecked Sendable {
        let lock = NSLock()
        var events: [StreamEvent] = []
        func add(_ e: StreamEvent) { lock.lock(); events.append(e); lock.unlock() }
    }
    let box = Box()
    do {
        let r = try await c.stream(ask) { box.add($0) }
        return (.success(r), box.events)
    } catch let e as ClaudeError {
        return (.failure(e), box.events)
    } catch {
        return (.failure(.network("\(error)")), box.events)
    }
}

func notes(_ events: [StreamEvent]) -> [String] {
    events.compactMap { if case let .thinking(s) = $0 { return s }; return nil }
}

func titles(_ events: [StreamEvent]) -> [String] {
    events.compactMap { if case let .title(s) = $0 { return s }; return nil }
}

func testHTTP(_ base: String) async {
    let pic = picture(448, 448, RGB(hex: "#1C2541")!)
    let items = wardrobe()
    ClaudeClient.useKeyHeader = false

    // Venue research: a whole answer, with web search.
    switch await send(client(base, "ok"), research()) {
    case .success(let r):
        let v = Answers.venue(r.text)
        check(v?.found == true && v?.openAtTime == "yes" && v?.sources.count == 1 && v?.notes == ["Book the terrace."], "venue read: \(String(describing: v))")
        check(r.input == 1000 && r.output == 500 && r.cacheRead == 200 && r.searches == 1, "token counts")
        let tokens: Double = (1000.0 * 4 + 500.0 * 20 + 200.0 * 0.2) / 1_000_000
        let expected: Double = tokens + 0.01
        check(abs(r.cost - expected) < 0.000001, "cost: \(r.cost)")
    case .failure(let e):
        check(false, "venue research: \(e)")
    }
    check(!ClaudeClient.useKeyHeader, "the Authorization header worked")

    // The request as the stand-in saw it.
    switch await send(client(base, "echo", workspace: "wrkspc_1"), research()) {
    case .success(let r):
        let seen = J.object(in: r.text) ?? [:]
        check(J.str(seen["tool"]) == "web_search_20260318" && J.str(seen["city"]) == "Bengaluru" && J.int(seen["maxUses"]) == 5, "search tool sent: \(seen)")
        check(J.str(seen["fallbacks"]) == "default" && J.str(seen["effort"]) == "medium" && J.bool(seen["format"]) == true, "fallbacks, effort and format sent")
        check(J.bool(seen["stream"]) == false && J.str(seen["thinking"]) == "" && J.str(seen["systemCached"]) == "ephemeral", "no notes, cached system prompt")
        check(J.str(seen["workspace"]) == "wrkspc_1" && J.str(seen["model"]) == "claude-opus-5-6", "workspace header and model")
    case .failure(let e):
        check(false, "echo: \(e)")
    }
    switch await send(client(base, "echo", model: "claude-haiku-5-5"), research()) {
    case .success(let r):
        let seen = J.object(in: r.text) ?? [:]
        check(J.str(seen["tool"]) == "web_search_20250305" && J.str(seen["fallbacks"]) == "", "Haiku: the basic search tool and no fallbacks: \(seen)")
    case .failure(let e):
        check(false, "echo with Haiku: \(e)")
    }

    // The parts some accounts cannot take are dropped one at a time.
    for scenario in ["nofallback", "noformat", "nosearch", "busy", "search", "restart"] {
        switch await send(client(base, scenario), research()) {
        case .success(let r):
            check(Answers.venue(r.text)?.name == "The Copper Hop", "\(scenario): venue read from \(r.text.prefix(80))")
        case .failure(let e):
            check(false, "\(scenario): \(e)")
        }
    }
    switch await send(client(base, "pause"), research()) {
    case .success(let r):
        check(Answers.venue(r.text)?.found == true && r.queries == ["copper hop indiranagar"] && r.searches == 2, "a paused search carries on: \(r.queries) \(r.searches)")
    case .failure(let e):
        check(false, "pause: \(e)")
    }
    // An answer that does not fit its format is asked for once more; its cost still counts.
    switch await send(client(base, "misfit"), research()) {
    case .success(let r): check(Answers.venue(r.text)?.found == true && r.output == 1000 && r.input == 2000, "a misfit is asked again, both paid: \(r.input) \(r.output)")
    case .failure(let e): check(false, "misfit: \(e)")
    }
    for (scenario, expected) in [("misfits", ClaudeError.misfit), ("cutoff", ClaudeError.cutOff)] {
        switch await send(client(base, scenario), research()) {
        case .success: check(false, "\(scenario) must not pass")
        case .failure(let e): check(e == expected, "\(scenario): \(e)")
        }
    }
    switch await send(client(base, "refuse"), research()) {
    case .success: check(false, "a refusal must not pass")
    case .failure(let e): check(e == .refused, "refusal: \(e)")
    }
    switch await send(client(base, "keyheader"), research()) {
    case .success: check(ClaudeClient.useKeyHeader, "x-api-key is used when Authorization is refused")
    case .failure(let e): check(false, "keyheader: \(e)")
    }
    ClaudeClient.useKeyHeader = false
    switch await send(client(base, "bad"), research()) {
    case .success: check(false, "a bad key must not pass")
    case .failure(let e): check(e == .http(401, "invalid x-api-key") && !ClaudeClient.useKeyHeader, "bad key: \(e)")
    }

    // Occasion styling, streamed.
    let (ask, _) = styling(pic)
    let (sr, events) = await stream(client(base, "ok"), ask)
    switch sr {
    case .success(let r):
        let a = Answers.ask(r.text, items: items, photoLabels: ["V1", "V2"])
        check(a?.looks.first?.codes == ["U1", "L1", "F1", "A1"] && a?.photosUsed == ["V1"], "looks read: \(String(describing: a?.looks.map { $0.codes })) used=\(String(describing: a?.photosUsed))")
        check(a?.palette.map { $0.hex } == ["#1F2A44", "#B5AB98"], "palette fixed: \(String(describing: a?.palette))")
        check(r.input == 1200 && r.cacheRead == 300 && r.output == 640 && r.stop == "end_turn", "stream counts: \(r.input) \(r.cacheRead) \(r.output) \(r.stop)")
        check(titles(events) == ["Reading the light in the photos.", "Weighing the navy against the room."] && notes(events).isEmpty, "titles streamed: \(titles(events))")
        check(events.contains { if case .text = $0 { return true }; return false }, "text streamed: \(events.count)")
    case .failure(let e):
        check(false, "styling: \(e)")
    }
    switch await stream(client(base, "echo"), ask).0 {
    case .success(let r):
        let seen = J.object(in: r.text) ?? [:]
        check(J.int(seen["images"]) == 7 && J.bool(seen["jpeg"]) == true && J.int(seen["labels"]) == 4, "pictures sent, each piece labelled: \(seen)")
        check(J.str(seen["lastCached"]) == "ephemeral" && J.str(seen["tool"]) == "none" && J.bool(seen["stream"]) == true && J.str(seen["effort"]) == "high", "styling request shape: \(seen)")
        check(J.str(seen["thinking"]) == "titles" && J.str(seen["betas"]) == "server-side-fallback-2026-07-01,thinking-display-titles-2026-12-01", "titles asked for, both betas sent: \(seen)")
    case .failure(let e):
        check(false, "styling echo: \(e)")
    }
    // The model before: summaries, as they come in time to be shown.
    let (older, olderEvents) = await stream(client(base, "ok", model: "claude-opus-5-5"), ask)
    if case .success(let r) = older {
        check(r.model == "claude-opus-5-5" && notes(olderEvents) == ["Looking at the light first. ", "Now the fit."] && titles(olderEvents).isEmpty, "Opus 5.5: summaries streamed: \(notes(olderEvents))")
    } else {
        check(false, "styling with Opus 5.5: \(older)")
    }
    switch await stream(client(base, "streamerror"), ask).0 {
    case .success(let r): check(Answers.ask(r.text, items: items, photoLabels: []) != nil, "an overloaded stream is tried again")
    case .failure(let e): check(false, "streamerror: \(e)")
    }
    switch await stream(client(base, "refuse"), ask).0 {
    case .success: check(false, "a streamed refusal must not pass")
    case .failure(let e): check(e == .refused, "streamed refusal: \(e)")
    }
    // Without titles, summaries; without those, no notes. The answer comes all the same.
    let without: [(String, [String])] = [("notitles", ["Looking at the light first. ", "Now the fit."]), ("nosummaries", [])]
    for (scenario, expected) in without {
        let (result, seen) = await stream(client(base, scenario), ask)
        if case .success(let r) = result {
            check(Answers.ask(r.text, items: items, photoLabels: []) != nil && notes(seen) == expected && titles(seen).isEmpty, "\(scenario): \(notes(seen))")
        } else {
            check(false, "\(scenario): \(result)")
        }
    }
    switch await stream(client(base, "restart"), ask).0 {
    case .success(let r): check(Answers.ask(r.text, items: items, photoLabels: [])?.looks.count == 1, "a start that was given up in a stream")
    case .failure(let e): check(false, "restart stream: \(e)")
    }
    switch await stream(client(base, "misfit"), ask).0 {
    case .success(let r): check(Answers.ask(r.text, items: items, photoLabels: []) != nil && r.output == 1280 && r.input == 2400, "a streamed misfit is asked again, both paid: \(r.input) \(r.output)")
    case .failure(let e): check(false, "misfit stream: \(e)")
    }
    for (scenario, expected) in [("misfits", ClaudeError.misfit), ("cutoff", ClaudeError.cutOff)] {
        switch await stream(client(base, scenario), ask).0 {
        case .success: check(false, "a streamed \(scenario) must not pass")
        case .failure(let e): check(e == expected, "streamed \(scenario): \(e)")
        }
    }

    // A mirror check, streamed, then a follow-up in plain text.
    let m = mirror(pic)
    switch await stream(client(base, "ok"), m).0 {
    case .success(let r):
        let rep = Answers.mirror(r.text, items: items)
        check(rep.map { abs($0.score - 8.3) < 0.001 } == true && rep?.swaps.map { $0.code } == ["U1", ""] && rep?.tweaks.count == 1, "report read: \(String(describing: rep))")
        var follow = m
        follow.messages.append(["role": "assistant", "content": r.text])
        follow.messages.append(["role": "user", "content": Prompts.mirrorFollowUp("Would the camel blazer work?")])
        follow.schema = nil
        follow.effort = "medium"
        switch await stream(client(base, "ok"), follow).0 {
        case .success(let f): check(f.text.hasPrefix("Yes. The camel blazer"), "follow-up: \(f.text.prefix(60))")
        case .failure(let e): check(false, "follow-up: \(e)")
        }
    case .failure(let e):
        check(false, "mirror: \(e)")
    }

    // Cataloguing new pieces: a whole answer, no search.
    let tb = Prompts.tagging([(index: 1, category: .upper, file: "t1"), (index: 2, category: .upper, file: "t2")])
    let tag = ClaudeAsk(system: Prompts.system, messages: [["role": "user", "content": content(tb, files: ["t1": pic, "t2": pic], cacheLast: false)]],
                        effort: "low", schema: Prompts.tagSchema, maxTokens: 8000)
    switch await send(client(base, "ok"), tag) {
    case .success(let r):
        let t = Answers.tags(r.text)
        check(t.count == 2 && t[0].formality == 5 && t[0].colors.map { $0.hex } == ["#AECBE8", "#1C2541"], "tags read: \(t)")
    case .failure(let e):
        check(false, "tagging: \(e)")
    }

    // The key check (free: lists models).
    switch await client(base, "ok").check() {
    case .success: check(true, "")
    case .failure(let e): check(false, "key check: \(e)")
    }
    switch await client(base, "keyheader").check() {
    case .success: check(ClaudeClient.useKeyHeader, "key check finds the header that works")
    case .failure(let e): check(false, "key check with x-api-key: \(e)")
    }
    ClaudeClient.useKeyHeader = false
    switch await client(base, "bad").check() {
    case .success: check(false, "a bad key must not pass the check")
    case .failure(let e): check(e == .http(401, "invalid x-api-key") && !ClaudeClient.useKeyHeader, "bad key check: \(e)")
    }

    // The weather: the city is looked up (an Indian match first), then its forecast.
    var w = Weather()
    w.geoBase = base
    w.base = base
    let soon = Date().addingTimeInterval(3 * 3600)
    let note = await w.note(city: "Bengaluru, Karnataka", at: soon)
    check(note?.place == "Bengaluru" && note?.zone == "Asia/Kolkata" && note?.tempC == 21 && note?.condition == "Partly cloudy", "forecast: \(String(describing: note))")
    check(note.map { abs($0.time.timeIntervalSince(soon)) <= 1800 } == true && note?.light.isEmpty == false, "the hour and its light")
    check(await w.note(city: "Bengaluru", at: Date().addingTimeInterval(30 * 86_400)) == nil, "beyond the forecast: none")
    check(await w.note(city: " ", at: soon) == nil, "no city: none")

    // Venue pictures: the search page, then the pictures (a refused one replaced by its thumbnail, a tiny one dropped).
    var f = VenuePhotoFinder()
    f.base = base
    let hits = await f.search("The Copper Hop Indiranagar interior")
    check(hits.count == 5 && hits.first?.title.hasPrefix("Inside & out The Copper Hop") == true, "hits: \(hits.map { $0.title })")
    let got = await f.fetch(hits, limit: 6, maxEdge: 512)
    check(got.map { $0.hit.page } == ["https://example.com/the-copper-hop/1", "https://example.org/copper-hop-review", "https://example.com/the-copper-hop/2"], "pictures kept in order: \(got.map { $0.hit.page })")
    let venue = await f.venueHits("The Copper Hop Indiranagar interior", name: "The Copper Hop")
    check(venue.found == 5 && venue.named.count == 4 && !venue.named.contains(where: { $0.title.contains("panda") }), "venue hits: \(venue.found) \(venue.named.map { $0.title })")
    let sizes = got.compactMap { ImageOps.size($0.jpeg) }
    check(sizes.count == 3 && sizes[0].w == 512 && sizes[1].w == 300, "picture sizes: \(sizes)")
    check(await f.fetch(hits, limit: 1).count == 1, "limit")
    var offline = VenuePhotoFinder()
    offline.base = "http://127.0.0.1:9"
    check(await offline.search("x").isEmpty, "no connection: no pictures")
}

@main
struct CoreTests {
    static func main() async {
        let args = CommandLine.arguments
        testModelChoice()
        testModels()
        testCatalog()
        testJSON()
        testAnswers()
        testBing()
        testWeather()
        testPrompts()
        testPalettes()
        testEstimate()
        testImages()
        await testGather()
        testClient()
        if args.count > 1 {
            await testHTTP(args[1])
        } else {
            print("(no stand-in server given: HTTP checks skipped)")
        }
        print("\(checks) checks, \(failures) failed")
        exit(failures == 0 ? 0 : 1)
    }
}
