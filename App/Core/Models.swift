import Foundation

// Everything Vastra keeps, as plain Codable values. Decoding is tolerant: a field that is missing or of an odd
// type takes its default instead of failing the whole file (an older or newer version may have written it).

extension KeyedDecodingContainer {
    func v<T: Decodable>(_ key: Key, _ fallback: T) -> T {
        ((try? decodeIfPresent(T.self, forKey: key)) ?? nil) ?? fallback
    }
}

enum Category: String, Codable, CaseIterable, Identifiable {
    case upper, lower, footwear, accessory

    var id: String { rawValue }

    var title: String {
        switch self {
        case .upper: return "Upper wear"
        case .lower: return "Lower wear"
        case .footwear: return "Footwear"
        case .accessory: return "Accessories"
        }
    }

    var short: String {
        switch self {
        case .upper: return "Upper"
        case .lower: return "Lower"
        case .footwear: return "Footwear"
        case .accessory: return "Accessories"
        }
    }

    /// The letter that starts a piece's code: U3, L1, F2, A5.
    var prefix: String {
        switch self {
        case .upper: return "U"
        case .lower: return "L"
        case .footwear: return "F"
        case .accessory: return "A"
        }
    }

    init?(code: String) {
        guard let p = code.trimmed.uppercased().first,
              let c = Category.allCases.first(where: { $0.prefix == String(p) }) else { return nil }
        self = c
    }

    /// Reads a category from a word a model or a person might use.
    static func parse(_ s: String) -> Category? {
        let t = s.lowercased()
        if let c = Category(rawValue: t) { return c }
        let words: [(Category, [String])] = [
            (.footwear, ["foot", "shoe", "sneaker", "boot", "loafer", "sandal", "slipper", "heel", "derby", "oxford shoe", "brogue", "mule", "chappal", "jutti", "mojari"]),
            (.accessory, ["accessor", "watch", "belt", "bag", "sunglass", "glasses", "cap", "hat", "scarf", "tie", "chain", "bracelet", "ring", "earring", "necklace", "pocket square", "wallet", "stole", "dupatta"]),
            (.lower, ["lower", "bottom", "trouser", "pant", "jean", "chino", "short", "skirt", "jogger", "cargo", "dhoti", "pyjama", "churidar", "palazzo", "legging"]),
            (.upper, ["upper", "top", "shirt", "tee", "t-shirt", "polo", "kurta", "jacket", "blazer", "sweater", "hoodie", "sweatshirt", "cardigan", "vest", "waistcoat", "overshirt", "blouse", "coat", "bandhgala", "dress"]),
        ]
        for (c, keys) in words where keys.contains(where: { t.contains($0) }) { return c }
        return nil
    }
}

struct NamedColor: Codable, Equatable, Hashable {
    var name: String
    var hex: String

    init(name: String, hex: String) {
        self.name = name
        self.hex = hex
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = c.v(.name, "")
        hex = c.v(.hex, "")
    }

    var rgb: RGB? { RGB(hex: hex) }
}

struct WardrobeItem: Codable, Identifiable, Equatable {
    var id = UUID()
    var code: String
    var category: Category
    var name = ""
    var kind = ""
    var colors: [NamedColor] = []
    var pattern = ""
    var fabric = ""
    var fit = ""
    /// 1 (lounge) to 5 (black tie); 0 = not known yet.
    var formality = 0
    /// 1 light, 2 mid, 3 warm; 0 = not known yet.
    var warmth = 0
    var season = ""
    /// The stylist's description of the piece (from tagging).
    var notes = ""
    /// The owner's own note ("sleeves a bit short", "gift from Amma").
    var myNote = ""
    var tagged = false
    var favorite = false
    var worn = 0
    var lastWorn: Date?
    var added = Date()
    var hasCutout = false

    init(code: String, category: Category) {
        self.code = code
        self.category = category
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.v(.id, UUID())
        category = c.v(.category, .upper)
        code = c.v(.code, category.prefix + "0")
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
        myNote = c.v(.myNote, "")
        tagged = c.v(.tagged, false)
        favorite = c.v(.favorite, false)
        worn = c.v(.worn, 0)
        lastWorn = c.v(.lastWorn, nil as Date?)
        added = c.v(.added, Date())
        hasCutout = c.v(.hasCutout, false)
    }

    var displayName: String { name.trimmed.isEmpty ? (kind.trimmed.isEmpty ? category.short + " piece" : kind) : name }
}

struct StyleProfile: Codable, Equatable {
    var name = ""
    /// "Menswear", "Womenswear" or "Both".
    var wears = ""
    var heightCm = 0
    var skinTone = ""
    var undertone = ""
    var skinHex = ""
    var contrast = ""
    var bodyType = ""
    var build = ""
    var faceShape = ""
    var facialFullness = ""
    var hair = ""
    var bestColors: [NamedColor] = []
    var avoidColors: [NamedColor] = []
    /// In the owner's words: how they like to dress, what they never wear.
    var style = ""
    var city = ""
    /// Where the colouring and shape notes came from ("your mirror check on 19 Dec").
    var learnedFrom = ""
    var updated: Date?
    var hasReference = false

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = c.v(.name, "")
        wears = c.v(.wears, "")
        heightCm = c.v(.heightCm, 0)
        skinTone = c.v(.skinTone, "")
        undertone = c.v(.undertone, "")
        skinHex = c.v(.skinHex, "")
        contrast = c.v(.contrast, "")
        bodyType = c.v(.bodyType, "")
        build = c.v(.build, "")
        faceShape = c.v(.faceShape, "")
        facialFullness = c.v(.facialFullness, "")
        hair = c.v(.hair, "")
        bestColors = c.v(.bestColors, [])
        avoidColors = c.v(.avoidColors, [])
        style = c.v(.style, "")
        city = c.v(.city, "")
        learnedFrom = c.v(.learnedFrom, "")
        updated = c.v(.updated, nil as Date?)
        hasReference = c.v(.hasReference, false)
    }

    /// True once the stylist has read the owner's colouring and shape (from a mirror check or by hand).
    var hasLooks: Bool { !skinTone.trimmed.isEmpty || !bodyType.trimmed.isEmpty || !faceShape.trimmed.isEmpty }
}

enum JobStatus: String, Codable {
    case pending, running, done, failed
}

struct Usage: Codable, Equatable {
    var input = 0
    var output = 0
    var cacheRead = 0
    var cacheWrite = 0
    var searches = 0
    var cost = 0.0
    var calls = 0
    var seconds = 0.0

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        input = c.v(.input, 0)
        output = c.v(.output, 0)
        cacheRead = c.v(.cacheRead, 0)
        cacheWrite = c.v(.cacheWrite, 0)
        searches = c.v(.searches, 0)
        cost = c.v(.cost, 0.0)
        calls = c.v(.calls, 0)
        seconds = c.v(.seconds, 0.0)
    }

    mutating func add(_ r: ClaudeReply) {
        input += r.input
        output += r.output
        cacheRead += r.cacheRead
        cacheWrite += r.cacheWrite
        searches += r.searches
        cost += r.cost
        calls += 1
        seconds += r.seconds
    }

    var tokens: Int { input + output + cacheRead + cacheWrite }
}

/// One paid request, for the monthly total in Me.
struct Spend: Codable, Equatable {
    var date: Date
    var task: String
    var model: String
    var cost: Double
}

/// One block of a request's first message, kept so that a follow-up can send exactly the same message again:
/// a piece of text, or a picture by its file name.
struct SentBlock: Codable, Equatable {
    var text = ""
    var file = ""
}

/// A message in the conversation after an answer ("make it more casual", "can I wear the black loafers?").
struct ChatTurn: Codable, Identifiable, Equatable {
    var id = UUID()
    var date = Date()
    var mine: Bool
    var text: String
    var looks: [Look] = []
    /// What the stylist's answer was, exactly as received (sent back with the next question).
    var raw = ""
    var failed = false

    init(mine: Bool, text: String, looks: [Look] = [], raw: String = "") {
        self.mine = mine
        self.text = text
        self.looks = looks
        self.raw = raw
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.v(.id, UUID())
        date = c.v(.date, Date())
        mine = c.v(.mine, false)
        text = c.v(.text, "")
        looks = c.v(.looks, [])
        raw = c.v(.raw, "")
        failed = c.v(.failed, false)
    }
}

// MARK: - Mirror check

struct Tweak: Codable, Equatable, Hashable {
    var title = ""
    var detail = ""
    /// fit, colour, proportion, grooming, accessories, footwear, layering, fabric
    var area = ""
    /// high, medium, low
    var impact = ""
    /// now (fix it before leaving), tailor, or next time
    var when = ""
}

struct Swap: Codable, Equatable, Hashable {
    var replace = ""
    /// A wardrobe code, or "" when the better piece is not in the wardrobe yet.
    var code = ""
    var with = ""
    var why = ""
}

struct PersonRead: Codable, Equatable {
    var skinTone = ""
    var undertone = ""
    var skinHex = ""
    var contrast = ""
    var bodyType = ""
    var build = ""
    var faceShape = ""
    var facialFullness = ""
    var hair = ""
    var heightRead = ""
}

struct MirrorReport: Codable, Equatable {
    var outfit = ""
    var lightRead = ""
    var me = PersonRead()
    var working: [String] = []
    var tweaks: [Tweak] = []
    var swaps: [Swap] = []
    var bestColors: [NamedColor] = []
    var avoidColors: [NamedColor] = []
    var grooming: [String] = []
    var finishingTouch = ""
    var photoNote = ""
    var headline = ""
    var score = 0.0
    var summary = ""
}

struct MirrorCheck: Codable, Identifiable, Equatable {
    var id = UUID()
    var date = Date()
    /// When the photo was taken (its EXIF time), if that is known.
    var taken: Date?
    var occasion = ""
    var askID: UUID?
    var lookTitle = ""
    var plannedCodes: [String] = []
    var hasFace = false
    var status: JobStatus = .pending
    var error = ""
    var report: MirrorReport?
    var weather: WeatherNote?
    var thread: [ChatTurn] = []
    var usage = Usage()
    /// The request as sent, for follow-ups.
    var sent: [SentBlock] = []
    var raw = ""
    var model = ""

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.v(.id, UUID())
        date = c.v(.date, Date())
        taken = c.v(.taken, nil as Date?)
        occasion = c.v(.occasion, "")
        askID = c.v(.askID, nil as UUID?)
        lookTitle = c.v(.lookTitle, "")
        plannedCodes = c.v(.plannedCodes, [])
        hasFace = c.v(.hasFace, false)
        status = c.v(.status, .pending)
        error = c.v(.error, "")
        report = c.v(.report, nil as MirrorReport?)
        weather = c.v(.weather, nil as WeatherNote?)
        thread = c.v(.thread, [])
        usage = c.v(.usage, Usage())
        sent = c.v(.sent, [])
        raw = c.v(.raw, "")
        model = c.v(.model, "")
    }

    var photoFile: String { "checks/\(id.uuidString).jpg" }
    var faceFile: String { "checks/\(id.uuidString)-face.jpg" }
}

// MARK: - Ask (occasion styling)

struct Source: Codable, Equatable, Hashable {
    var title = ""
    var url = ""

    var host: String {
        guard let h = URL(string: url)?.host else { return "" }
        return h.hasPrefix("www.") ? String(h.dropFirst(4)) : h
    }
}

struct VenueBrief: Codable, Equatable {
    var found = false
    var name = ""
    var branch = ""
    var city = ""
    var address = ""
    var kind = ""
    var ambience = ""
    var lighting = ""
    var interiorColors: [String] = []
    var seating = ""
    var crowd = ""
    var dressCode = ""
    var music = ""
    var setting = ""
    var hours = ""
    /// yes, no or unknown
    var openAtTime = "unknown"
    var hoursNote = ""
    var notes: [String] = []
    var imageQuery = ""
    var otherBranches: [String] = []
    var sources: [Source] = []

    var title: String {
        let n = name.trimmed
        guard !n.isEmpty else { return "" }
        let b = branch.trimmed
        return b.isEmpty ? n : "\(n) · \(b)"
    }
}

struct VenuePhoto: Codable, Identifiable, Equatable {
    var id = UUID()
    var label: String
    var file: String
    var page = ""
    var title = ""
    var mine = false

    var host: String {
        guard let h = URL(string: page)?.host else { return mine ? "Your photo" : "" }
        return h.hasPrefix("www.") ? String(h.dropFirst(4)) : h
    }
}

struct LookItem: Codable, Equatable, Hashable {
    var code = ""
    var role = ""
    var how = ""
}

struct Look: Codable, Equatable, Identifiable {
    var id = UUID()
    var title = ""
    var vibe = ""
    var items: [LookItem] = []
    var why = ""
    var colorStory = ""
    var styling: [String] = []
    var grooming = ""
    var fitCheck = ""

    var codes: [String] { items.map { $0.code } }
}

struct Buy: Codable, Equatable, Hashable {
    var item = ""
    var why = ""
}

struct AskResult: Codable, Equatable {
    var read = ""
    var dressCode = ""
    var palette: [NamedColor] = []
    var looks: [Look] = []
    var avoid: [String] = []
    var buy: [Buy] = []
    var activityNote = ""
    var photosUsed: [String] = []
}

enum AskStage: String, Codable {
    case research, photos, weather, styling, done
}

struct AskSession: Codable, Identifiable, Equatable {
    var id = UUID()
    var created = Date()
    var occasion = ""
    var activity = ""
    var when = Date()
    var stage: AskStage = .research
    var status: JobStatus = .pending
    var error = ""
    var venue: VenueBrief?
    var photos: [VenuePhoto] = []
    var weather: WeatherNote?
    var result: AskResult?
    var thread: [ChatTurn] = []
    var usage = Usage()
    /// The look the owner said they wore.
    var wornLook: UUID?
    var sent: [SentBlock] = []
    var raw = ""
    var model = ""
    /// Searches the research step ran (shown while it works and afterwards).
    var searches: [String] = []

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.v(.id, UUID())
        created = c.v(.created, Date())
        occasion = c.v(.occasion, "")
        activity = c.v(.activity, "")
        when = c.v(.when, Date())
        stage = c.v(.stage, .research)
        status = c.v(.status, .pending)
        error = c.v(.error, "")
        venue = c.v(.venue, nil as VenueBrief?)
        photos = c.v(.photos, [])
        weather = c.v(.weather, nil as WeatherNote?)
        result = c.v(.result, nil as AskResult?)
        thread = c.v(.thread, [])
        usage = c.v(.usage, Usage())
        wornLook = c.v(.wornLook, nil as UUID?)
        sent = c.v(.sent, [])
        raw = c.v(.raw, "")
        model = c.v(.model, "")
        searches = c.v(.searches, [])
    }

    var folder: String { "asks/\(id.uuidString)" }

    /// Every look of the answer and of later rounds, newest last.
    var allLooks: [Look] { (result?.looks ?? []) + thread.flatMap { $0.looks } }
}

struct AppData: Codable, Equatable {
    var version = 1
    var profile = StyleProfile()
    var items: [WardrobeItem] = []
    var checks: [MirrorCheck] = []
    var asks: [AskSession] = []
    /// The last number used for each category's codes (a code is never given out twice).
    var counters: [String: Int] = [:]
    var spend: [Spend] = []

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = c.v(.version, 1)
        profile = c.v(.profile, StyleProfile())
        items = c.v(.items, [])
        checks = c.v(.checks, [])
        asks = c.v(.asks, [])
        counters = c.v(.counters, [:])
        spend = c.v(.spend, [])
    }

    /// The next free code for a category ("U7"), counting the codes already in use too.
    mutating func nextCode(for category: Category) -> String {
        let used = items.filter { $0.category == category }.compactMap { Int($0.code.dropFirst()) }.max() ?? 0
        let n = max(counters[category.rawValue] ?? 0, used) + 1
        counters[category.rawValue] = n
        return category.prefix + String(n)
    }

    func item(code: String) -> WardrobeItem? {
        let c = code.trimmed.uppercased()
        return items.first { $0.code.uppercased() == c }
    }
}

// MARK: - Tolerant decoding for the nested answer types (same file: the synthesized coding keys are private)

extension Tweak {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(title: c.v(.title, ""), detail: c.v(.detail, ""), area: c.v(.area, ""), impact: c.v(.impact, ""), when: c.v(.when, ""))
    }
}

extension Swap {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(replace: c.v(.replace, ""), code: c.v(.code, ""), with: c.v(.with, ""), why: c.v(.why, ""))
    }
}

extension PersonRead {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(skinTone: c.v(.skinTone, ""), undertone: c.v(.undertone, ""), skinHex: c.v(.skinHex, ""),
                  contrast: c.v(.contrast, ""), bodyType: c.v(.bodyType, ""), build: c.v(.build, ""),
                  faceShape: c.v(.faceShape, ""), facialFullness: c.v(.facialFullness, ""), hair: c.v(.hair, ""),
                  heightRead: c.v(.heightRead, ""))
    }
}

extension MirrorReport {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        outfit = c.v(.outfit, "")
        lightRead = c.v(.lightRead, "")
        me = c.v(.me, PersonRead())
        working = c.v(.working, [])
        tweaks = c.v(.tweaks, [])
        swaps = c.v(.swaps, [])
        bestColors = c.v(.bestColors, [])
        avoidColors = c.v(.avoidColors, [])
        grooming = c.v(.grooming, [])
        finishingTouch = c.v(.finishingTouch, "")
        photoNote = c.v(.photoNote, "")
        headline = c.v(.headline, "")
        score = c.v(.score, 0.0)
        summary = c.v(.summary, "")
    }
}

extension Source {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(title: c.v(.title, ""), url: c.v(.url, ""))
    }
}

extension VenueBrief {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        found = c.v(.found, false)
        name = c.v(.name, "")
        branch = c.v(.branch, "")
        city = c.v(.city, "")
        address = c.v(.address, "")
        kind = c.v(.kind, "")
        ambience = c.v(.ambience, "")
        lighting = c.v(.lighting, "")
        interiorColors = c.v(.interiorColors, [])
        seating = c.v(.seating, "")
        crowd = c.v(.crowd, "")
        dressCode = c.v(.dressCode, "")
        music = c.v(.music, "")
        setting = c.v(.setting, "")
        hours = c.v(.hours, "")
        openAtTime = c.v(.openAtTime, "unknown")
        hoursNote = c.v(.hoursNote, "")
        notes = c.v(.notes, [])
        imageQuery = c.v(.imageQuery, "")
        otherBranches = c.v(.otherBranches, [])
        sources = c.v(.sources, [])
    }
}

extension VenuePhoto {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(id: c.v(.id, UUID()), label: c.v(.label, ""), file: c.v(.file, ""), page: c.v(.page, ""),
                  title: c.v(.title, ""), mine: c.v(.mine, false))
    }
}

extension LookItem {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(code: c.v(.code, ""), role: c.v(.role, ""), how: c.v(.how, ""))
    }
}

extension Look {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        id = c.v(.id, UUID())
        title = c.v(.title, "")
        vibe = c.v(.vibe, "")
        items = c.v(.items, [])
        why = c.v(.why, "")
        colorStory = c.v(.colorStory, "")
        styling = c.v(.styling, [])
        grooming = c.v(.grooming, "")
        fitCheck = c.v(.fitCheck, "")
    }
}

extension Buy {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(item: c.v(.item, ""), why: c.v(.why, ""))
    }
}

extension AskResult {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        read = c.v(.read, "")
        dressCode = c.v(.dressCode, "")
        palette = c.v(.palette, [])
        looks = c.v(.looks, [])
        avoid = c.v(.avoid, [])
        buy = c.v(.buy, [])
        activityNote = c.v(.activityNote, "")
        photosUsed = c.v(.photosUsed, [])
    }
}

extension Spend {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(date: c.v(.date, Date()), task: c.v(.task, ""), model: c.v(.model, ""), cost: c.v(.cost, 0.0))
    }
}

extension SentBlock {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(text: c.v(.text, ""), file: c.v(.file, ""))
    }
}
