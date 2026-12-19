import CoreGraphics
import Foundation
import UIKit

/// Invented sample data for the test hooks: a made-up person, wardrobe pieces drawn in code, a drawn mirror photo
/// and drawn scenes of a made-up venue. No real person, photo or place is in here.
@MainActor
enum Demo {
    enum Shape { case shirt, polo, tee, blazer, kurta, chinos, jeans, trousers, sneakers, loafers, boots, watch, belt, sunglasses }

    struct Piece {
        var code: String
        var category: Category
        var name: String
        var kind: String
        var shape: Shape
        var colors: [NamedColor]
        var pattern = "solid"
        var fabric: String
        var fit: String
        var formality: Int
        var warmth: Int
        var season: String
        var notes: String
        var favorite = false
        var worn = 0
        var wornDaysAgo: Int?
    }

    struct Outfit {
        var top: String
        var bottom: String
        var shoes: String
        var belt: String?
        var rolled: Bool
    }

    static let outfitA = Outfit(top: "#1F2A44", bottom: "#C8BBA2", shoes: "#A9744F", belt: "#5A3A28", rolled: true)
    static let outfitB = Outfit(top: "#F3F1EC", bottom: "#3B3D42", shoes: "#4A3125", belt: nil, rolled: false)

    static let pieces: [Piece] = [
        Piece(code: "U1", category: .upper, name: "White oxford shirt", kind: "button-down shirt", shape: .shirt,
              colors: [NamedColor(name: "white", hex: "#F3F1EC")], fabric: "cotton oxford", fit: "slim", formality: 3, warmth: 1,
              season: "all year", notes: "a crisp button-down collar; the anchor of most smart-casual looks", favorite: true, worn: 9, wornDaysAgo: 4),
        Piece(code: "U2", category: .upper, name: "Navy linen shirt", kind: "linen shirt", shape: .shirt,
              colors: [NamedColor(name: "navy", hex: "#1F2A44")], fabric: "linen", fit: "regular", formality: 3, warmth: 1,
              season: "summer", notes: "slightly textured linen in a deep navy; best with the sleeves rolled twice", favorite: true, worn: 6, wornDaysAgo: 1),
        Piece(code: "U3", category: .upper, name: "Olive polo", kind: "polo shirt", shape: .polo,
              colors: [NamedColor(name: "olive", hex: "#5B6236")], fabric: "cotton piqué", fit: "slim", formality: 2, warmth: 1,
              season: "summer", notes: "a soft olive piqué with a short placket; dresses up jeans without trying", worn: 4, wornDaysAgo: 9),
        Piece(code: "U4", category: .upper, name: "Charcoal crew tee", kind: "t-shirt", shape: .tee,
              colors: [NamedColor(name: "charcoal", hex: "#3A3B3F")], fabric: "cotton jersey", fit: "regular", formality: 1, warmth: 1,
              season: "all year", notes: "a heavy jersey tee that holds its shape; good under a blazer", worn: 12, wornDaysAgo: 2),
        Piece(code: "U5", category: .upper, name: "Camel unstructured blazer", kind: "blazer", shape: .blazer,
              colors: [NamedColor(name: "camel", hex: "#B08A5B")], fabric: "wool-linen blend", fit: "tailored", formality: 4, warmth: 2,
              season: "autumn to winter", notes: "soft shoulders and no lining; the easiest way to lift jeans or chinos", favorite: true, worn: 3, wornDaysAgo: 20),
        Piece(code: "U6", category: .upper, name: "Ivory short kurta", kind: "kurta", shape: .kurta,
              colors: [NamedColor(name: "ivory", hex: "#ECE5D5")], pattern: "self-embroidered", fabric: "cotton", fit: "regular", formality: 3, warmth: 1,
              season: "all year", notes: "a hip-length kurta with fine self-embroidery at the placket; festive without being loud", worn: 2),
        Piece(code: "L1", category: .lower, name: "Stone chinos", kind: "chinos", shape: .chinos,
              colors: [NamedColor(name: "stone", hex: "#C8BBA2")], fabric: "cotton twill with stretch", fit: "slim tapered", formality: 3, warmth: 2,
              season: "all year", notes: "a warm stone between beige and grey; works with every top here", favorite: true, worn: 10, wornDaysAgo: 1),
        Piece(code: "L2", category: .lower, name: "Dark indigo jeans", kind: "jeans", shape: .jeans,
              colors: [NamedColor(name: "indigo", hex: "#25324D")], fabric: "denim", fit: "slim", formality: 2, warmth: 2,
              season: "all year", notes: "a clean dark wash with no fading; smart enough for dinner", worn: 15, wornDaysAgo: 6),
        Piece(code: "L3", category: .lower, name: "Charcoal wool trousers", kind: "trousers", shape: .trousers,
              colors: [NamedColor(name: "charcoal", hex: "#3B3D42")], fabric: "wool", fit: "tailored", formality: 4, warmth: 2,
              season: "all year", notes: "pressed with a sharp crease; office and formal evenings", worn: 5, wornDaysAgo: 4),
        Piece(code: "F1", category: .footwear, name: "White leather sneakers", kind: "low-top sneakers", shape: .sneakers,
              colors: [NamedColor(name: "white", hex: "#F2F0EA")], fabric: "leather", fit: "", formality: 2, warmth: 1,
              season: "all year", notes: "minimal white leather with a tonal sole; kept clean they go almost anywhere", worn: 18, wornDaysAgo: 2),
        Piece(code: "F2", category: .footwear, name: "Tan suede loafers", kind: "penny loafers", shape: .loafers,
              colors: [NamedColor(name: "tan", hex: "#A9744F")], fabric: "suede", fit: "", formality: 4, warmth: 1,
              season: "dry weather", notes: "soft tan suede; best without socks, and not in the rain", favorite: true, worn: 7, wornDaysAgo: 1),
        Piece(code: "F3", category: .footwear, name: "Dark brown Chelsea boots", kind: "Chelsea boots", shape: .boots,
              colors: [NamedColor(name: "dark brown", hex: "#4A3125")], fabric: "leather", fit: "", formality: 3, warmth: 2,
              season: "autumn to winter", notes: "polished leather with elastic sides; sharp with slim trousers", worn: 5, wornDaysAgo: 4),
        Piece(code: "A1", category: .accessory, name: "Steel watch, brown strap", kind: "watch", shape: .watch,
              colors: [NamedColor(name: "silver", hex: "#C0C2C4"), NamedColor(name: "brown", hex: "#6B4428")], fabric: "steel and leather", fit: "",
              formality: 3, warmth: 0, season: "all year", notes: "a 38 mm steel case with a navy dial on a brown leather strap", favorite: true, worn: 20, wornDaysAgo: 1),
        Piece(code: "A2", category: .accessory, name: "Brown leather belt", kind: "belt", shape: .belt,
              colors: [NamedColor(name: "brown", hex: "#5A3A28")], fabric: "leather", fit: "", formality: 3, warmth: 0,
              season: "all year", notes: "a slim belt with a brushed steel buckle; matches the loafers and the boots", worn: 11, wornDaysAgo: 1),
        Piece(code: "A3", category: .accessory, name: "Tortoiseshell sunglasses", kind: "sunglasses", shape: .sunglasses,
              colors: [NamedColor(name: "tortoiseshell", hex: "#6B4A2B")], fabric: "acetate", fit: "", formality: 2, warmth: 0,
              season: "summer", notes: "rounded square frames in warm tortoiseshell; they suit an oval face", worn: 6),
    ]

    /// What the stylist's thinking looks like while it works (for pictures of the waiting screens).
    static let thinking = "Looking at the light first: a warm bulb overhead and some window light from the left, so the navy reads a touch deeper than it is. The shoulder seam sits right on the shoulder bone. The sleeves are long at the wrist, which makes the shirt look borrowed. Now the trousers: the break over the loafer is clean."

    // MARK: The data

    static func data() -> AppData {
        let fm = FileManager.default
        try? fm.removeItem(at: Paths.demo)
        try? fm.createDirectory(at: Paths.demo, withIntermediateDirectories: true)
        let now = Date()
        let cal = Calendar.current
        /// A local time some days back (checks are taken at believable hours, whenever the demo is shown).
        func daysAgo(_ days: Int, _ hour: Int, _ minute: Int) -> Date {
            let day = cal.date(byAdding: .day, value: -days, to: now) ?? now
            return cal.date(bySettingHour: hour, minute: minute, second: 0, of: day) ?? day
        }
        var d = AppData()

        var p = StyleProfile()
        p.name = "Kabir"
        p.wears = "Menswear"
        p.heightCm = 178
        p.city = "Bengaluru"
        p.style = "Clean and minimal, no big logos. Earthy colours. Never shorts for dinner."
        p.skinTone = "medium, wheatish"
        p.undertone = "warm"
        p.skinHex = "#B98A68"
        p.contrast = "medium"
        p.bodyType = "rectangle"
        p.build = "lean, broad shoulders"
        p.faceShape = "oval"
        p.facialFullness = "balanced"
        p.hair = "short, dark brown, trimmed beard"
        p.bestColors = [NamedColor(name: "navy", hex: "#1F2A44"), NamedColor(name: "olive", hex: "#5B6236"),
                        NamedColor(name: "camel", hex: "#B08A5B"), NamedColor(name: "rust", hex: "#A0522D"),
                        NamedColor(name: "ivory", hex: "#ECE5D5")]
        p.avoidColors = [NamedColor(name: "pastel yellow", hex: "#F2E6A0"), NamedColor(name: "icy grey", hex: "#D8DEE4")]
        p.learnedFrom = "your mirror check of " + Clock.format(now.addingTimeInterval(-5 * 86_400), "d MMM yyyy")
        p.updated = now
        d.profile = p

        for (i, x) in pieces.enumerated() {
            var it = WardrobeItem(code: x.code, category: x.category)
            it.name = x.name
            it.kind = x.kind
            it.colors = x.colors
            it.pattern = x.pattern
            it.fabric = x.fabric
            it.fit = x.fit
            it.formality = x.formality
            it.warmth = x.warmth
            it.season = x.season
            it.notes = x.notes
            it.favorite = x.favorite
            it.worn = x.worn
            it.tagged = true
            it.hasCutout = true
            it.added = now.addingTimeInterval(-Double(60 - i) * 86_400)
            if let days = x.wornDaysAgo { it.lastWorn = cal.date(byAdding: .day, value: -days, to: now) }
            if x.code == "L1" { it.myNote = "Slightly long; I turn the hem up once." }
            if let cut = garment(x.shape, x.colors.map { $0.hex }) { writePiece(it.id, cut) }
            d.items.append(it)
            d.counters[x.category.rawValue] = max(d.counters[x.category.rawValue] ?? 0, Int(x.code.dropFirst()) ?? 0)
        }

        // Mirror checks: a recent one with a conversation, and an older one.
        var c1 = MirrorCheck()
        c1.date = daysAgo(1, 17, 50)
        c1.taken = c1.date
        c1.occasion = "Dinner with friends on a rooftop"
        c1.status = .done
        c1.hasFace = true
        c1.model = ClaudeModel.default
        c1.weather = weather(temp: 23, feels: 24, code: 1, humidity: 61, rain: 5, light: "golden hour", at: c1.date)
        c1.report = reportA()
        c1.usage = usage(input: 14_200, output: 2_150, cacheRead: 0, cost: 0.10, seconds: 41, calls: 2)
        c1.thread = [
            ChatTurn(mine: true, text: "Would the camel blazer work over this?"),
            ChatTurn(mine: false, text: "Yes, if the evening cools down. The [U5] blazer over the navy shirt is a classic pairing, and camel next to navy flatters your warm skin. Roll the shirt sleeves down under it, and keep the [F2] loafers: they already match the camel."),
        ]
        if let img = mirrorImage(outfitA) {
            if let j = ImageOps.jpeg(img, quality: 0.86) { write(j, c1.photoFile) }
            if let f = ImageOps.crop(img, CGRect(x: 290, y: 130, width: 320, height: 360)), let j = ImageOps.jpeg(f, quality: 0.88) { write(j, c1.faceFile) }
        }

        var c2 = MirrorCheck()
        c2.date = daysAgo(4, 9, 10)
        c2.taken = c2.date
        c2.occasion = "Office, a client meeting"
        c2.status = .done
        c2.hasFace = true
        c2.model = ClaudeModel.default
        c2.weather = weather(temp: 26, feels: 27, code: 3, humidity: 55, rain: 10, light: "daylight", at: c2.date)
        c2.report = reportB()
        c2.usage = usage(input: 13_900, output: 1_880, cacheRead: 0, cost: 0.09, seconds: 37, calls: 1)
        if let img = mirrorImage(outfitB), let j = ImageOps.jpeg(img, quality: 0.86) { write(j, c2.photoFile) }
        d.checks = [c1, c2]

        // Occasions: one answered, with a follow-up, and one that stopped.
        var a = AskSession()
        a.created = now.addingTimeInterval(-3 * 3600)
        a.occasion = "A date at The Copper Hop, Indiranagar"
        a.activity = "Dinner, Drinks"
        let tomorrow = cal.date(byAdding: .day, value: 1, to: now) ?? now
        a.when = cal.date(bySettingHour: 20, minute: 0, second: 0, of: tomorrow) ?? tomorrow
        a.stage = .done
        a.status = .done
        a.model = ClaudeModel.default
        a.searches = ["The Copper Hop Indiranagar", "The Copper Hop Indiranagar ambience dress code"]
        a.venue = venue()
        a.weather = weather(temp: 21, feels: 21, code: 2, humidity: 68, rain: 10, light: "after dark", at: a.when)
        let titles = ["Brick, copper tanks and Edison bulbs inside", "The terrace at night", "The bar counter"]
        let scenes: [CGImage?] = [venueBrick(), venueTerrace(), venueBar()]
        for (n, scene) in scenes.enumerated() {
            let file = "\(a.folder)/v\(n + 1).jpg"
            if let img = scene, let j = ImageOps.jpeg(img, quality: 0.84) { write(j, file) }
            a.photos.append(VenuePhoto(label: "V\(n + 1)", file: file, page: "https://example.com/the-copper-hop/photos", title: titles[n]))
        }
        a.result = askResult()
        a.raw = "{}"
        a.thread = [
            ChatTurn(mine: true, text: "Something a little more casual?"),
            ChatTurn(mine: false, text: "Easy. Drop the shirt for the [U3] olive polo and keep it relaxed with jeans and the white sneakers. Olive is one of your best colours and it looks rich under amber light.", looks: [lookCasual()]),
        ]
        a.usage = usage(input: 33_800, output: 4_100, cacheRead: 21_000, cost: 0.31, seconds: 84, calls: 3, searches: 2)

        var b = AskSession()
        b.created = now.addingTimeInterval(-50 * 3600)
        b.occasion = "My cousin's sangeet on Saturday evening"
        b.activity = "Dancing"
        b.when = cal.nextDate(after: now, matching: DateComponents(hour: 19, minute: 0, weekday: 7), matchingPolicy: .nextTime) ?? now
        b.stage = .styling
        b.status = .failed
        b.error = "The connection dropped before the answer arrived. Tap Try again."
        d.asks = [a, b]

        d.spend = [Spend(date: c2.date, task: "mirror", model: ClaudeModel.default, cost: 0.09),
                   Spend(date: c1.date, task: "mirror", model: ClaudeModel.default, cost: 0.10),
                   Spend(date: a.created, task: "ask", model: ClaudeModel.default, cost: 0.31),
                   Spend(date: a.created, task: "tagging", model: ClaudeModel.default, cost: 0.06)]
        return d
    }

    private static func usage(input: Int, output: Int, cacheRead: Int, cost: Double, seconds: Double, calls: Int, searches: Int = 0) -> Usage {
        var u = Usage()
        u.input = input
        u.output = output
        u.cacheRead = cacheRead
        u.cost = cost
        u.seconds = seconds
        u.calls = calls
        u.searches = searches
        return u
    }

    private static func weather(temp: Double, feels: Double, code: Int, humidity: Int, rain: Int, light: String, at: Date) -> WeatherNote {
        var w = WeatherNote()
        w.place = "Bengaluru"
        w.time = at
        w.tempC = temp
        w.feelsC = feels
        w.code = code
        w.humidity = humidity
        w.rainChance = rain
        w.windKmh = 9
        w.zone = "Asia/Kolkata"
        w.light = light
        let cal = Calendar.current
        w.sunrise = cal.date(bySettingHour: 6, minute: 38, second: 0, of: at)
        w.sunset = cal.date(bySettingHour: 18, minute: 5, second: 0, of: at)
        return w
    }

    private static func reportA() -> MirrorReport {
        var r = MirrorReport()
        r.outfit = "Navy linen shirt [U2], stone chinos [L1], tan suede loafers [F2]"
        r.headline = "Easy, warm and nearly there"
        r.score = 8.2
        r.summary = "Navy next to your warm skin is a strong frame for the face, and the [L1] chinos keep it relaxed. Two small fixes take this from good to sharp: the sleeves and the belt."
        r.lightRead = "A warm bulb overhead with some window light from the left, so colours read a little warmer than they are."
        r.me = PersonRead(skinTone: "medium, wheatish", undertone: "warm", skinHex: "#B98A68", contrast: "medium", bodyType: "rectangle",
                          build: "lean, broad shoulders", faceShape: "oval", facialFullness: "balanced", hair: "short, dark brown, trimmed beard",
                          heightRead: "about 178 cm, going by the mirror frame")
        r.working = ["The [U2] shirt sits right at the shoulder and its navy suits your warm undertone.",
                     "Stone and tan keep the palette earthy and easy, right for a rooftop.",
                     "The trouser length breaks cleanly on the loafer: correct for no socks."]
        r.tweaks = [Tweak(title: "Roll the sleeves twice, to just below the elbow", detail: "At the wrist they look like a shirt you forgot to button. Two neat rolls show the forearm and the [A1] watch.", area: "fit", impact: "high", when: "now"),
                    Tweak(title: "Add the brown belt", detail: "With the shirt tucked in, the waist reads empty. The [A2] belt ties in the loafers.", area: "accessories", impact: "medium", when: "now"),
                    Tweak(title: "Taper the chinos at the hem", detail: "There is a little extra width over the shoe. A tailor can take in a centimetre for a cleaner line.", area: "fit", impact: "low", when: "tailor")]
        r.swaps = [Swap(replace: "no layer for later", code: "U5", with: "camel unstructured blazer", why: "Rooftops get breezy after nine. The [U5] blazer adds shape at the shoulder and camel is one of your colours."),
                   Swap(replace: "the plain silhouette", code: "", with: "an olive or rust overshirt", why: "Your wardrobe has nothing between a shirt and a blazer; an overshirt would cover half your evenings.")]
        r.bestColors = [NamedColor(name: "navy", hex: "#1F2A44"), NamedColor(name: "olive", hex: "#5B6236"), NamedColor(name: "camel", hex: "#B08A5B"),
                        NamedColor(name: "rust", hex: "#A0522D"), NamedColor(name: "ivory", hex: "#ECE5D5")]
        r.avoidColors = [NamedColor(name: "pastel yellow", hex: "#F2E6A0"), NamedColor(name: "icy grey", hex: "#D8DEE4")]
        r.grooming = ["The beard line is soft at the cheek; a quick trim sharpens the jaw.", "A little matte product keeps the hair from going flat in the humidity."]
        r.finishingTouch = "Wear the [A1] watch on the left wrist with the sleeves rolled: its brown strap picks up the loafers."
        r.photoNote = "Stand a step further back so the shoes aren't cut off, and turn off the overhead light: it flattens the face."
        return r
    }

    private static func reportB() -> MirrorReport {
        var r = MirrorReport()
        r.outfit = "White oxford shirt [U1], charcoal wool trousers [L3], dark brown Chelsea boots [F3]"
        r.headline = "Sharp, but the boots fight the trousers"
        r.score = 7.1
        r.summary = "The white [U1] shirt and charcoal [L3] trousers are a clean office pairing. The chunky boots pull it towards the weekend."
        r.lightRead = "Daylight from a window: colours read true."
        r.me = PersonRead(skinTone: "medium, wheatish", undertone: "warm", skinHex: "#B98A68", contrast: "medium", bodyType: "rectangle",
                          build: "lean, broad shoulders", faceShape: "oval", facialFullness: "balanced", hair: "short, dark brown, trimmed beard",
                          heightRead: "about 178 cm")
        r.working = ["The shirt is well pressed and the collar stands up properly.", "Charcoal is a softer, warmer choice than black for your colouring."]
        r.tweaks = [Tweak(title: "Swap the boots for loafers", detail: "The [F2] loafers are sleeker and lighter under wool trousers.", area: "footwear", impact: "high", when: "now"),
                    Tweak(title: "Tuck the shirt fully", detail: "It is puffing at the back, which reads untidy when you stand to present.", area: "fit", impact: "medium", when: "now")]
        r.swaps = [Swap(replace: "dark brown Chelsea boots", code: "F2", with: "tan suede loafers", why: "Lighter shoes keep the eye moving up to the face.")]
        r.bestColors = [NamedColor(name: "navy", hex: "#1F2A44"), NamedColor(name: "olive", hex: "#5B6236"), NamedColor(name: "camel", hex: "#B08A5B")]
        r.grooming = ["Fine as it is."]
        r.finishingTouch = "Add the [A2] belt; a bare waist with a tucked shirt looks unfinished."
        r.photoNote = "Good light. Hold the phone at chest height for truer proportions."
        return r
    }

    private static func venue() -> VenueBrief {
        var v = VenueBrief()
        v.found = true
        v.name = "The Copper Hop"
        v.branch = "Indiranagar"
        v.city = "Bengaluru"
        v.address = "12th Main, HAL 2nd Stage, Indiranagar"
        v.kind = "Brewpub"
        v.ambience = "A two-level brewpub with exposed brick, copper brew tanks behind glass and warm Edison bulbs. Downstairs is loud and busy; the terrace is calmer, with plants and string lights."
        v.lighting = "low and warm: amber bulbs indoors, string lights on the terrace"
        v.interiorColors = ["exposed brick", "copper", "dark wood", "green plants"]
        v.seating = "high tables and bar stools downstairs, sofas and low tables on the terrace"
        v.crowd = "young professionals, groups and couples"
        v.dressCode = "smart casual, nothing posted"
        v.music = "indie and retro rock, a live band on weekends"
        v.setting = "indoors with an open terrace"
        v.hours = "12 PM to 1 AM, every day"
        v.openAtTime = "yes"
        v.hoursNote = "Busiest after 9 PM; book the terrace."
        v.notes = ["The terrace is first come unless you book.", "Bar stools downstairs: trousers with a little stretch sit better."]
        v.imageQuery = "The Copper Hop Indiranagar interior"
        v.otherBranches = ["Whitefield"]
        v.sources = [Source(title: "The Copper Hop (sample listing)", url: "https://example.com/the-copper-hop")]
        return v
    }

    private static func look(_ title: String, _ vibe: String, _ items: [(String, String, String)], why: String, story: String,
                             styling: [String], grooming: String, fit: String) -> Look {
        var l = Look()
        l.title = title
        l.vibe = vibe
        l.items = items.map { LookItem(code: $0.0, role: $0.1, how: $0.2) }
        l.why = why
        l.colorStory = story
        l.styling = styling
        l.grooming = grooming
        l.fitCheck = fit
        return l
    }

    private static func lookCasual() -> Look {
        look("Olive and indigo, off duty", "Relaxed and warm, still put together",
             [("U3", "top", "untucked, collar flat, top button open"), ("L2", "bottom", "one cuff at the hem"),
              ("F1", "shoes", "no-show socks"), ("A1", "watch", "left wrist")],
             why: "Olive is one of your best colours and the [L2] jeans keep it easy. The [F1] sneakers stop it looking like office wear.",
             story: "Olive, indigo and white: cool and warm in balance, with the watch strap as the only brown.",
             styling: ["Untucked, so the hem must sit at the middle of the fly.", "Push the sleeves up a little if it's warm."],
             grooming: "Same beard trim; skip the hair product for a softer look.",
             fit: "The polo shouldn't pull across the chest when you sit.")
    }

    private static func askResult() -> AskResult {
        var r = AskResult()
        r.read = "The Copper Hop is warm, dim and full of brick and copper, so mid-tones and earthy colours glow there while black disappears. It's smart casual: one notch sharper than the room means a good shirt rather than a tee, and no blazer unless it's soft. Tomorrow night should be about 21° and dry, comfortable for linen."
        r.dressCode = "Smart casual, one notch up"
        r.palette = [NamedColor(name: "navy", hex: "#1F2A44"), NamedColor(name: "camel", hex: "#B08A5B"),
                     NamedColor(name: "stone", hex: "#C8BBA2"), NamedColor(name: "ivory", hex: "#ECE5D5")]
        r.looks = [
            look("Warm navy, easy terrace", "Relaxed, confident, quietly put together",
                 [("U2", "shirt", "tucked, sleeves rolled twice, top button open"), ("L1", "trousers", "hem just touching the loafer"),
                  ("F2", "shoes", "no-show socks"), ("A2", "belt", "matches the loafers"), ("A1", "watch", "left wrist")],
                 why: "Navy is your strongest colour near the face, and under amber light it reads rich rather than dark. The [L1] chinos and [F2] loafers pick up the brick and copper of the room.",
                 story: "Navy, stone and tan: the same family as the room's brick and copper, so you belong without blending in.",
                 styling: ["Tuck the shirt fully so the belt shows.", "Two rolls on the sleeves, no more."],
                 grooming: "Tidy the beard line; a little matte product in the hair.",
                 fit: "Shoulder seams on the shoulder bone; nothing pulls at the buttons when you sit."),
            look("Camel layer for later", "Polished and soft, ready for the terrace breeze",
                 [("U4", "base", "smooth, tucked in"), ("U5", "layer", "unbuttoned, sleeves pushed up a little"),
                  ("L2", "trousers", "no break at the hem"), ("F1", "shoes", "clean, no-show socks"), ("A1", "watch", "left wrist")],
                 why: "A tee under the [U5] blazer is the room's dress code exactly, and camel glows under warm light. Take the blazer off downstairs where it's hot.",
                 story: "Camel over charcoal with indigo: warm on top, cool below, white at the feet.",
                 styling: ["Push the blazer sleeves to the forearm.", "Leave the blazer open."],
                 grooming: "A clean beard line and nothing heavier in the hair.",
                 fit: "The blazer should close without pulling, even if you wear it open."),
        ]
        r.avoid = ["Black head to toe: it disappears under amber light.", "Shorts or sliders: the room is casual but a date isn't.", "The [L3] wool trousers: too formal for a brewpub."]
        r.buy = [Buy(item: "An olive or rust overshirt", why: "Nothing in your wardrobe sits between a shirt and a blazer; an overshirt would cover half your evenings.")]
        r.activityNote = "Bar stools downstairs and low sofas on the terrace: the [L1] chinos have room to sit, so skip anything tight at the knee."
        r.photosUsed = ["V1", "V2"]
        return r
    }

    private static func writePiece(_ id: UUID, _ cut: CGImage) {
        let trimmed = ImageOps.opaqueBounds(cut).flatMap { ImageOps.crop(cut, $0) } ?? cut
        if let png = ImageOps.png(trimmed) { write(png, Store.cutFile(id)) }
        if let photo = ImageOps.flattened(trimmed, padding: 0.06), let j = ImageOps.jpeg(photo, quality: 0.85) { write(j, Store.photoFile(id)) }
        if let small = ImageOps.scaled(trimmed, maxEdge: 420), let card = ImageOps.flattened(small, padding: 0.07),
           let j = ImageOps.jpeg(card, quality: 0.85) { write(j, Store.cardFile(id)) }
    }

    private static func write(_ data: Data, _ rel: String) {
        let u = Paths.demo.appendingPathComponent(rel)
        try? FileManager.default.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: u, options: [.atomic])
    }

    // MARK: Samples for the add-a-piece path

    private static func sample(_ c: Category, _ k: Int) -> (Shape, String) {
        switch c {
        case .upper: return k % 2 == 0 ? (.shirt, "#8FB3D9") : (.tee, "#B8452F")
        case .lower: return k % 2 == 0 ? (.chinos, "#6B6E3F") : (.jeans, "#3A4F73")
        case .footwear: return k % 2 == 0 ? (.sneakers, "#2B2B2B") : (.loafers, "#5A3A28")
        case .accessory: return k % 2 == 0 ? (.watch, "#C0C2C4") : (.sunglasses, "#2A2A2A")
        }
    }

    /// A piece as a cut-out (as if pasted from Photos).
    static func sampleCut(_ c: Category, _ k: Int) -> CGImage? {
        let s = sample(c, k)
        return garment(s.0, [s.1])
    }

    /// A piece photographed on a plain light background (for the camera and Photos path).
    static func samplePhoto(_ c: Category, _ k: Int) -> Data? {
        let s = sample(c, k)
        guard let cut = garment(s.0, [s.1]) else { return nil }
        let img = render(900, 1100, opaque: true) { ctx in
            gradient(ctx, CGRect(x: 0, y: 0, width: 900, height: 1100), ["#ECE7DF", "#D9D2C6"], vertical: true)
            ctx.saveGState()
            ctx.setShadow(offset: CGSize(width: 0, height: 18), blur: 40, color: UIColor.black.withAlphaComponent(0.25).cgColor)
            UIImage(cgImage: cut).draw(in: CGRect(x: 150, y: 190, width: 600, height: 720))
            ctx.restoreGState()
        }
        return img.flatMap { ImageOps.jpeg($0, quality: 0.88) }
    }

    // MARK: Drawing helpers

    private static func ui(_ hex: String, _ alpha: CGFloat = 1) -> UIColor {
        let c = RGB(hex: hex) ?? RGB(r: 0.5, g: 0.5, b: 0.5)
        return UIColor(red: CGFloat(c.r), green: CGFloat(c.g), blue: CGFloat(c.b), alpha: alpha)
    }

    /// k > 0 lightens towards white, k < 0 darkens towards black.
    private static func shade(_ c: UIColor, _ k: CGFloat) -> UIColor {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        c.getRed(&r, green: &g, blue: &b, alpha: &a)
        if k >= 0 { return UIColor(red: r + (1 - r) * k, green: g + (1 - g) * k, blue: b + (1 - b) * k, alpha: a) }
        return UIColor(red: r * (1 + k), green: g * (1 + k), blue: b * (1 + k), alpha: a)
    }

    private static func render(_ w: Int, _ h: Int, opaque: Bool, _ draw: (CGContext) -> Void) -> CGImage? {
        let f = UIGraphicsImageRendererFormat()
        f.scale = 1
        f.opaque = opaque
        f.preferredRange = .standard
        return UIGraphicsImageRenderer(size: CGSize(width: w, height: h), format: f).image { draw($0.cgContext) }.cgImage
    }

    private static func gradient(_ ctx: CGContext, _ rect: CGRect, _ hexes: [String], vertical: Bool) {
        let colors = hexes.map { ui($0).cgColor } as CFArray
        guard let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: nil) else { return }
        ctx.saveGState()
        ctx.clip(to: rect)
        let end = vertical ? CGPoint(x: rect.minX, y: rect.maxY) : CGPoint(x: rect.maxX, y: rect.minY)
        ctx.drawLinearGradient(g, start: CGPoint(x: rect.minX, y: rect.minY), end: end, options: [])
        ctx.restoreGState()
    }

    private static func glow(_ ctx: CGContext, _ center: CGPoint, _ radius: CGFloat, _ hex: String, _ alpha: CGFloat) {
        let colors = [ui(hex, alpha).cgColor, ui(hex, 0).cgColor] as CFArray
        guard let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) else { return }
        ctx.drawRadialGradient(g, startCenter: center, startRadius: 0, endCenter: center, endRadius: radius, options: [])
    }

    /// A closed shape through grid points (100 x 120 grid, `k` pixels a unit) with softly rounded corners.
    nonisolated private static func shape(_ pts: [(CGFloat, CGFloat)], r: CGFloat = 1.2, k: CGFloat = 6) -> UIBezierPath {
        let p = pts.map { CGPoint(x: $0.0 * k, y: $0.1 * k) }
        let path = CGMutablePath()
        let n = p.count
        path.move(to: CGPoint(x: (p[n - 1].x + p[0].x) / 2, y: (p[n - 1].y + p[0].y) / 2))
        for i in 0..<n { path.addArc(tangent1End: p[i], tangent2End: p[(i + 1) % n], radius: r * k) }
        path.closeSubpath()
        return UIBezierPath(cgPath: path)
    }

    nonisolated private static func line(_ pts: [(CGFloat, CGFloat)], k: CGFloat = 6) -> UIBezierPath {
        let path = UIBezierPath()
        for (i, q) in pts.enumerated() {
            let pt = CGPoint(x: q.0 * k, y: q.1 * k)
            if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
        }
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        return path
    }

    /// Fills a part with its colour, lit from the top left, and draws its edge.
    private static func part(_ ctx: CGContext, _ path: UIBezierPath, _ c: UIColor, edge: CGFloat = 3) {
        ctx.saveGState()
        path.addClip()
        let b = path.bounds
        let colors = [shade(c, 0.16).cgColor, c.cgColor, shade(c, -0.2).cgColor] as CFArray
        if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.45, 1]) {
            ctx.drawLinearGradient(g, start: CGPoint(x: b.minX, y: b.minY), end: CGPoint(x: b.maxX, y: b.maxY), options: [])
        }
        ctx.restoreGState()
        shade(c, -0.42).withAlphaComponent(0.9).setStroke()
        path.lineWidth = edge
        path.stroke()
    }

    /// A seam or a fold: a thin darker line.
    private static func seam(_ path: UIBezierPath, _ c: UIColor, width: CGFloat = 2.5, dashed: Bool = false, alpha: CGFloat = 0.55) {
        shade(c, -0.38).withAlphaComponent(alpha).setStroke()
        path.lineWidth = width
        if dashed { path.setLineDash([7, 6], count: 2, phase: 0) }
        path.stroke()
    }

    private static func dot(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ c: UIColor, k: CGFloat = 6) {
        c.setFill()
        UIBezierPath(ovalIn: CGRect(x: (x - r) * k, y: (y - r) * k, width: 2 * r * k, height: 2 * r * k)).fill()
    }

    // MARK: Garments (600 x 720, transparent)

    static func garment(_ s: Shape, _ hexes: [String]) -> CGImage? {
        let c = ui(hexes.first ?? "#888888")
        let c2 = ui(hexes.count > 1 ? hexes[1] : "#6B4428")
        return render(600, 720, opaque: false) { ctx in
            switch s {
            case .shirt: shirt(ctx, c, long: true, collar: true)
            case .polo: shirt(ctx, c, long: false, collar: true)
            case .tee: shirt(ctx, c, long: false, collar: false)
            case .blazer: blazer(ctx, c)
            case .kurta: kurta(ctx, c)
            case .chinos: trousers(ctx, c, denim: false, crease: false)
            case .jeans: trousers(ctx, c, denim: true, crease: false)
            case .trousers: trousers(ctx, c, denim: false, crease: true)
            case .sneakers: shoes(ctx, c, kind: 0)
            case .loafers: shoes(ctx, c, kind: 1)
            case .boots: shoes(ctx, c, kind: 2)
            case .watch: watch(ctx, c, strap: c2)
            case .belt: belt(ctx, c)
            case .sunglasses: sunglasses(ctx, c)
            }
        }
    }

    private static func shirt(_ ctx: CGContext, _ c: UIColor, long: Bool, collar: Bool) {
        // Sleeves first, then the body over them.
        if long {
            part(ctx, shape([(31, 15), (21, 30), (10, 88), (20, 92), (29, 46), (31, 36)]), c)
            part(ctx, shape([(69, 15), (79, 30), (90, 88), (80, 92), (71, 46), (69, 36)]), c)
            seam(line([(11.5, 82), (21.5, 86)]), c)
            seam(line([(88.5, 82), (78.5, 86)]), c)
        } else {
            part(ctx, shape([(31, 15), (19, 26), (13, 42), (25, 47), (30, 38)]), c)
            part(ctx, shape([(69, 15), (81, 26), (87, 42), (75, 47), (70, 38)]), c)
        }
        let body = shape([(41, 11), (30, 15), (29, 36), (30, 104), (40, 106.5), (50, 107.5), (60, 106.5), (70, 104), (71, 36), (70, 15), (59, 11), (50, 16)], r: 1.0)
        part(ctx, body, c)
        if collar && long {
            seam(line([(50, 19), (50, 106)]), c, width: 2)
            for y in stride(from: CGFloat(28), through: 92, by: 12.8) { dot(51.6, y, 0.75, shade(c, -0.3)) }
            seam(line([(36, 31), (44, 31), (44, 40), (36, 40)]), c, width: 2)
            part(ctx, shape([(41, 10), (50, 18), (46, 25), (38, 16)], r: 0.6), shade(c, 0.05), edge: 2.5)
            part(ctx, shape([(59, 10), (50, 18), (54, 25), (62, 16)], r: 0.6), shade(c, 0.05), edge: 2.5)
        } else if collar {
            seam(line([(50, 17), (50, 36)]), c, width: 2)
            dot(51.6, 25, 0.75, shade(c, -0.3))
            dot(51.6, 32, 0.75, shade(c, -0.3))
            part(ctx, shape([(41, 10), (50, 17), (47, 23), (37, 17)], r: 0.6), shade(c, 0.05), edge: 2.5)
            part(ctx, shape([(59, 10), (50, 17), (53, 23), (63, 17)], r: 0.6), shade(c, 0.05), edge: 2.5)
            seam(line([(14, 40), (25.5, 44.5)]), c)
            seam(line([(86, 40), (74.5, 44.5)]), c)
        } else {
            let neck = UIBezierPath()
            neck.move(to: CGPoint(x: 41 * 6, y: 11 * 6))
            neck.addQuadCurve(to: CGPoint(x: 59 * 6, y: 11 * 6), controlPoint: CGPoint(x: 50 * 6, y: 22 * 6))
            seam(neck, c, width: 5, alpha: 0.4)
            seam(line([(14, 40), (25.5, 44.5)]), c)
            seam(line([(86, 40), (74.5, 44.5)]), c)
        }
    }

    private static func blazer(_ ctx: CGContext, _ c: UIColor) {
        part(ctx, shape([(30, 14), (19, 30), (10, 88), (21, 92), (29, 48), (31, 36)]), c)
        part(ctx, shape([(70, 14), (81, 30), (90, 88), (79, 92), (71, 48), (69, 36)]), c)
        part(ctx, shape([(41, 10), (29, 14), (28, 36), (29, 104), (50, 108), (71, 104), (72, 36), (71, 14), (59, 10), (50, 60)], r: 1.0), c)
        // The shirt in the opening, then the lapels.
        part(ctx, shape([(43, 10), (57, 10), (50, 58)], r: 0.4), ui("#F3F1EC"), edge: 2)
        part(ctx, shape([(43, 10), (37, 14), (34, 27), (38.5, 28.5), (48.5, 61), (50, 62)], r: 0.5), shade(c, 0.06), edge: 2.5)
        part(ctx, shape([(57, 10), (63, 14), (66, 27), (61.5, 28.5), (51.5, 61), (50, 62)], r: 0.5), shade(c, 0.06), edge: 2.5)
        seam(line([(50, 62), (50, 107)]), c, width: 2)
        dot(50, 68, 1.0, shade(c, -0.45))
        dot(50, 80, 1.0, shade(c, -0.45))
        seam(line([(33, 78), (44, 78)]), c, width: 3)
        seam(line([(56, 78), (67, 78)]), c, width: 3)
        seam(line([(57, 36), (65, 35)]), c, width: 3)
        seam(line([(12, 84), (22, 87)]), c)
        seam(line([(88, 84), (78, 87)]), c)
    }

    private static func kurta(_ ctx: CGContext, _ c: UIColor) {
        part(ctx, shape([(32, 15), (21, 30), (12, 88), (22, 91), (30, 46), (32, 36)]), c)
        part(ctx, shape([(68, 15), (79, 30), (88, 88), (78, 91), (70, 46), (68, 36)]), c)
        part(ctx, shape([(43, 11), (32, 15), (31, 36), (30, 116), (49, 117), (51, 117), (70, 116), (69, 36), (68, 15), (57, 11), (50, 13)], r: 0.9), c)
        part(ctx, shape([(43, 8), (57, 8), (57, 12), (43, 12)], r: 0.6), shade(c, -0.04), edge: 2)
        seam(line([(50, 12), (50, 48)]), c, width: 2)
        for y in stride(from: CGFloat(18), through: 44, by: 8.5) { dot(51.4, y, 0.7, shade(c, -0.35)) }
        // Self-embroidery: small motifs down both sides of the placket.
        for y in stride(from: CGFloat(16), through: 46, by: 5) {
            seam(line([(46, y), (47.5, y + 1.5), (46, y + 3)]), c, width: 1.6, alpha: 0.45)
            seam(line([(54, y), (52.5, y + 1.5), (54, y + 3)]), c, width: 1.6, alpha: 0.45)
        }
        seam(line([(30.5, 102), (30.5, 116)]), c, width: 2)
        seam(line([(69.5, 102), (69.5, 116)]), c, width: 2)
    }

    private static func trousers(_ ctx: CGContext, _ c: UIColor, denim: Bool, crease: Bool) {
        let legs = shape([(28, 13), (72, 13), (73, 50), (69, 113), (53.5, 113), (50.5, 44), (49.5, 44), (46.5, 113), (31, 113), (27, 50)], r: 0.9)
        part(ctx, legs, c)
        part(ctx, shape([(27.5, 7), (72.5, 7), (72.5, 14), (27.5, 14)], r: 0.6), shade(c, -0.05), edge: 2.5)
        for x in [CGFloat(32), 43, 57, 68] {
            part(ctx, shape([(x - 1, 6), (x + 1, 6), (x + 1, 15), (x - 1, 15)], r: 0.3), shade(c, -0.08), edge: 1.5)
        }
        let fly = UIBezierPath()
        fly.move(to: CGPoint(x: 50 * 6, y: 14 * 6))
        fly.addLine(to: CGPoint(x: 50 * 6, y: 34 * 6))
        fly.addQuadCurve(to: CGPoint(x: 45 * 6, y: 38 * 6), controlPoint: CGPoint(x: 50 * 6, y: 38 * 6))
        let stitch = denim ? ui("#D08A3A") : c
        seam(fly, stitch, width: 2.2, dashed: denim, alpha: denim ? 0.9 : 0.55)
        seam(line([(30, 15), (36, 28)]), stitch, width: 2.2, dashed: denim, alpha: denim ? 0.9 : 0.55)
        seam(line([(70, 15), (64, 28)]), stitch, width: 2.2, dashed: denim, alpha: denim ? 0.9 : 0.55)
        if denim {
            seam(line([(61, 16), (66, 16), (66, 21), (61, 21)]), stitch, width: 2, dashed: true, alpha: 0.9)
            seam(line([(31.3, 108), (46.7, 108)]), stitch, width: 2, dashed: true, alpha: 0.9)
            seam(line([(53.3, 108), (68.7, 108)]), stitch, width: 2, dashed: true, alpha: 0.9)
            // A soft fade down the thighs.
            ctx.saveGState()
            legs.addClip()
            glow(ctx, CGPoint(x: 38 * 6, y: 58 * 6), 100, "#FFFFFF", 0.12)
            glow(ctx, CGPoint(x: 62 * 6, y: 58 * 6), 100, "#FFFFFF", 0.12)
            ctx.restoreGState()
        }
        if crease {
            seam(line([(38.5, 16), (39, 111)]), c, width: 2, alpha: 0.35)
            seam(line([(61.5, 16), (61, 111)]), c, width: 2, alpha: 0.35)
        }
    }

    private static func shoes(_ ctx: CGContext, _ c: UIColor, kind: Int) {
        // Two shoes: the far one a little higher and darker, the near one in front.
        for (dx, dy, dark) in [(CGFloat(6), CGFloat(-14), CGFloat(-0.12)), (CGFloat(0), CGFloat(0), CGFloat(0))] {
            let col = shade(c, dark)
            func at(_ pts: [(CGFloat, CGFloat)]) -> [(CGFloat, CGFloat)] { pts.map { ($0.0 + dx, $0.1 + dy) } }
            switch kind {
            case 0:
                part(ctx, shape(at([(8, 78), (93, 78), (93, 86), (8, 86)]), r: 1.5), ui("#F4F3EF"), edge: 2.5)
                part(ctx, shape(at([(9, 79), (8, 58), (16, 50), (28, 53), (40, 44), (52, 50), (78, 64), (92, 70), (93, 79)]), r: 2), col)
                for i in 0..<4 {
                    let x = CGFloat(42 + i * 6)
                    seam(line(at([(x, 48 + CGFloat(i) * 3.2), (x + 5, 52 + CGFloat(i) * 3.2)])), col, width: 3, alpha: 0.6)
                }
                seam(line(at([(12, 72), (90, 74)])), col, width: 2, dashed: true, alpha: 0.4)
                part(ctx, shape(at([(8, 60), (12, 56), (12, 76), (8, 76)]), r: 0.8), shade(col, -0.1), edge: 1.5)
            case 1:
                part(ctx, shape(at([(9, 80), (93, 80), (93, 85), (9, 85)]), r: 1.2), shade(col, -0.45), edge: 2)
                part(ctx, shape(at([(10, 80), (10, 63), (24, 63), (40, 58), (58, 59), (80, 66), (92, 72), (93, 80)]), r: 2.2), col)
                part(ctx, shape(at([(42, 60), (62, 61), (62, 66), (42, 65)]), r: 0.8), shade(col, -0.08), edge: 2)
                seam(line(at([(48, 62.5), (56, 63)])), col, width: 3, alpha: 0.7)
                seam(line(at([(12, 66), (40, 61)])), col, width: 2, alpha: 0.45)
            default:
                part(ctx, shape(at([(12, 82), (93, 82), (93, 88), (12, 88)]), r: 1.2), shade(col, -0.5), edge: 2)
                part(ctx, shape(at([(13, 82), (12, 22), (38, 20), (44, 52), (64, 62), (84, 68), (93, 74), (93, 82)]), r: 2), col)
                part(ctx, shape(at([(24, 26), (36, 25), (39, 50), (27, 52)]), r: 1.2), shade(col, -0.25), edge: 1.5)
                for i in 0..<4 { seam(line(at([(26.5 + CGFloat(i) * 3, 28), (28 + CGFloat(i) * 3, 50)])), col, width: 1.5, alpha: 0.35) }
                part(ctx, shape(at([(10, 18), (16, 18), (16, 26), (10, 26)]), r: 0.6), shade(col, 0.05), edge: 1.5)
            }
        }
    }

    private static func watch(_ ctx: CGContext, _ steel: UIColor, strap: UIColor) {
        part(ctx, shape([(42, 4), (58, 4), (59, 46), (41, 46)], r: 2.5), strap)
        part(ctx, shape([(41, 74), (59, 74), (58, 116), (42, 116)], r: 2.5), strap)
        for y in [CGFloat(86), 93, 100] { dot(50, y, 1.1, shade(strap, -0.5)) }
        seam(line([(43.5, 6), (43.5, 44)]), strap, width: 1.5, dashed: true, alpha: 0.5)
        seam(line([(56.5, 6), (56.5, 44)]), strap, width: 1.5, dashed: true, alpha: 0.5)
        part(ctx, shape([(68, 57), (72, 57), (72, 63), (68, 63)], r: 0.5), steel, edge: 1.5)
        let caseRect = CGRect(x: 32 * 6, y: 42 * 6, width: 36 * 6, height: 36 * 6)
        part(ctx, UIBezierPath(ovalIn: caseRect), steel, edge: 3)
        let dial = caseRect.insetBy(dx: 4.2 * 6, dy: 4.2 * 6)
        part(ctx, UIBezierPath(ovalIn: dial), ui("#1E2A44"), edge: 2)
        let center = CGPoint(x: dial.midX, y: dial.midY)
        for i in 0..<12 {
            let a = CGFloat(i) * .pi / 6
            let r1 = dial.width / 2 * 0.78, r2 = dial.width / 2 * (i % 3 == 0 ? 0.6 : 0.68)
            let m = UIBezierPath()
            m.move(to: CGPoint(x: center.x + cos(a) * r1, y: center.y + sin(a) * r1))
            m.addLine(to: CGPoint(x: center.x + cos(a) * r2, y: center.y + sin(a) * r2))
            m.lineWidth = i % 3 == 0 ? 5 : 3
            UIColor(white: 0.92, alpha: 1).setStroke()
            m.stroke()
        }
        let hands = [(CGFloat(-0.9), dial.width * 0.26, CGFloat(7)), (CGFloat(0.6), dial.width * 0.36, CGFloat(5))]
        for (a, len, w) in hands {
            let h = UIBezierPath()
            h.move(to: center)
            h.addLine(to: CGPoint(x: center.x + cos(a - .pi / 2) * len, y: center.y + sin(a - .pi / 2) * len))
            h.lineWidth = w
            h.lineCapStyle = .round
            UIColor(white: 0.95, alpha: 1).setStroke()
            h.stroke()
        }
        UIColor(white: 1, alpha: 0.18).setFill()
        UIBezierPath(ovalIn: CGRect(x: dial.minX + dial.width * 0.18, y: dial.minY + dial.height * 0.08, width: dial.width * 0.42, height: dial.height * 0.22)).fill()
    }

    private static func belt(_ ctx: CGContext, _ c: UIColor) {
        // Rolled up, the way belts sit in a drawer.
        let center = CGPoint(x: 300, y: 380)
        for (i, r) in [CGFloat(190), 150, 110].enumerated() {
            let ring = UIBezierPath(arcCenter: center, radius: r, startAngle: 0, endAngle: 2 * .pi, clockwise: true)
            shade(c, -0.42).setStroke()
            ring.lineWidth = 54
            ring.stroke()
            shade(c, CGFloat(i) * 0.05).setStroke()
            ring.lineWidth = 48
            ring.stroke()
            let stitchRing = UIBezierPath(arcCenter: center, radius: r + 17, startAngle: 0, endAngle: 2 * .pi, clockwise: true)
            seam(stitchRing, c, width: 1.6, dashed: true, alpha: 0.5)
        }
        let tail = UIBezierPath(roundedRect: CGRect(x: 300, y: 166, width: 210, height: 48), cornerRadius: 22)
        part(ctx, tail, c)
        for x in [CGFloat(400), 432, 464] { dot(x / 6, 190.0 / 6, 1.0, shade(c, -0.55)) }
        let buckle = UIBezierPath(roundedRect: CGRect(x: 250, y: 150, width: 64, height: 80), cornerRadius: 12)
        buckle.lineWidth = 12
        ui("#9EA3A8").setStroke()
        buckle.stroke()
        let prong = UIBezierPath()
        prong.move(to: CGPoint(x: 252, y: 190))
        prong.addLine(to: CGPoint(x: 330, y: 190))
        prong.lineWidth = 7
        prong.lineCapStyle = .round
        ui("#B8BCC0").setStroke()
        prong.stroke()
    }

    private static func sunglasses(_ ctx: CGContext, _ c: UIColor) {
        let lensL = shape([(12, 48), (45, 48), (44, 66), (36, 73), (20, 73), (13, 66)], r: 4)
        let lensR = shape([(55, 48), (88, 48), (87, 66), (80, 73), (64, 73), (56, 66)], r: 4)
        for lens in [lensL, lensR] {
            lens.lineWidth = 30
            shade(c, -0.25).setStroke()
            lens.stroke()
            c.setStroke()
            lens.lineWidth = 24
            lens.stroke()
            ctx.saveGState()
            lens.addClip()
            let b = lens.bounds
            if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                  colors: [ui("#3E4A3C").cgColor, ui("#151A16").cgColor] as CFArray, locations: [0, 1]) {
                ctx.drawLinearGradient(g, start: CGPoint(x: b.minX, y: b.minY), end: CGPoint(x: b.maxX, y: b.maxY), options: [])
            }
            UIColor(white: 1, alpha: 0.14).setFill()
            UIBezierPath(ovalIn: CGRect(x: b.minX + b.width * 0.1, y: b.minY + 6, width: b.width * 0.5, height: b.height * 0.3)).fill()
            ctx.restoreGState()
        }
        let bridge = UIBezierPath()
        bridge.move(to: CGPoint(x: 45 * 6, y: 52 * 6))
        bridge.addQuadCurve(to: CGPoint(x: 55 * 6, y: 52 * 6), controlPoint: CGPoint(x: 50 * 6, y: 46 * 6))
        bridge.lineWidth = 16
        bridge.lineCapStyle = .round
        c.setStroke()
        bridge.stroke()
        for (from, to) in [((12.0, 50.0), (3.0, 47.0)), ((88.0, 50.0), (97.0, 47.0))] {
            let arm = line([(CGFloat(from.0), CGFloat(from.1)), (CGFloat(to.0), CGFloat(to.1))])
            arm.lineWidth = 14
            c.setStroke()
            arm.stroke()
        }
        // Tortoiseshell flecks on the rims.
        var rnd = Seeded(7)
        ctx.saveGState()
        let rims = UIBezierPath()
        rims.append(lensL)
        rims.append(lensR)
        let outline = rims.cgPath.copy(strokingWithWidth: 30, lineCap: .round, lineJoin: .round, miterLimit: 4)
        ctx.addPath(outline)
        ctx.clip()
        for _ in 0..<140 {
            let x = 40 + rnd.next() * 520, y = 270 + rnd.next() * 200
            ui(rnd.next() > 0.5 ? "#C8873E" : "#2A1A0E", 0.55).setFill()
            UIBezierPath(ovalIn: CGRect(x: x, y: y, width: 8 + rnd.next() * 14, height: 5 + rnd.next() * 9)).fill()
        }
        ctx.restoreGState()
    }

    // MARK: The mirror photo (900 x 1600)

    static func mirrorPhoto(_ o: Outfit) -> Data? { mirrorImage(o).flatMap { ImageOps.jpeg($0, quality: 0.86) } }

    static func mirrorImage(_ o: Outfit) -> CGImage? {
        render(900, 1600, opaque: true) { ctx in
            // The room in the mirror: a warm wall, window light from the left, a wooden floor.
            gradient(ctx, CGRect(x: 0, y: 0, width: 900, height: 1300), ["#D8C9B2", "#C2B096"], vertical: true)
            glow(ctx, CGPoint(x: -80, y: 520), 820, "#FFF6E6", 0.55)
            gradient(ctx, CGRect(x: 0, y: 1300, width: 900, height: 300), ["#8A6A4B", "#5E4430"], vertical: true)
            for i in 0..<7 {
                let y = CGFloat(1300 + i * 46)
                ui("#4A3424", 0.35).setFill()
                UIBezierPath(rect: CGRect(x: 0, y: y, width: 900, height: 2)).fill()
            }
            ui("#B9A688").setFill()
            UIBezierPath(rect: CGRect(x: 0, y: 1286, width: 900, height: 16)).fill()
            // A shadow on the floor.
            ui("#000000", 0.22).setFill()
            UIBezierPath(ovalIn: CGRect(x: 280, y: 1430, width: 340, height: 50)).fill()

            let skin = ui("#B98A68")
            let top = ui(o.top)
            let bottom = ui(o.bottom)
            let shoes = ui(o.shoes)
            func px(_ pts: [(CGFloat, CGFloat)], r: CGFloat = 10) -> UIBezierPath { shape(pts.map { ($0.0, $0.1) }, r: r, k: 1) }

            // Legs and shoes.
            part(ctx, px([(338, 800), (450, 800), (446, 1410), (360, 1410)], r: 14), bottom)
            part(ctx, px([(450, 800), (562, 800), (540, 1410), (454, 1410)], r: 14), bottom)
            seam(line([(450, 812), (450, 900)], k: 1), bottom, width: 3)
            part(ctx, px([(352, 1400), (452, 1404), (458, 1446), (330, 1446)], r: 18), shoes)
            part(ctx, px([(448, 1404), (548, 1400), (572, 1446), (444, 1446)], r: 18), shoes)
            // The arm that hangs (behind the body at the shoulder).
            part(ctx, px([(300, 430), (352, 450), (330, 660), (282, 650)], r: 26), top)
            if o.rolled {
                part(ctx, px([(284, 640), (330, 650), (322, 830), (290, 828)], r: 18), skin)
                part(ctx, px([(280, 628), (334, 640), (332, 676), (278, 664)], r: 10), shade(top, 0.06))
                ui("#C0C2C4").setFill()
                UIBezierPath(roundedRect: CGRect(x: 289, y: 776, width: 34, height: 22), cornerRadius: 6).fill()
            } else {
                part(ctx, px([(284, 640), (330, 650), (322, 820), (290, 818)], r: 18), top)
            }
            part(ctx, UIBezierPath(ovalIn: CGRect(x: 284, y: 815, width: 42, height: 62)), skin)
            // The body.
            part(ctx, px([(300, 425), (420, 400), (480, 400), (600, 425), (572, 620), (566, 800), (334, 800), (328, 620)], r: 34), top)
            seam(line([(450, 430), (450, 795)], k: 1), top, width: 3)
            if let b = o.belt {
                part(ctx, px([(334, 782), (566, 782), (566, 808), (334, 808)], r: 4), ui(b))
                ui("#B8BCC0").setStroke()
                let buckle = UIBezierPath(roundedRect: CGRect(x: 434, y: 780, width: 32, height: 30), cornerRadius: 5)
                buckle.lineWidth = 5
                buckle.stroke()
            }
            // Neck, collar and head.
            part(ctx, px([(424, 362), (476, 362), (480, 412), (420, 412)], r: 10), skin, edge: 2)
            part(ctx, px([(410, 400), (450, 430), (430, 452), (398, 418)], r: 6), shade(top, 0.08), edge: 2)
            part(ctx, px([(490, 400), (450, 430), (470, 452), (502, 418)], r: 6), shade(top, 0.08), edge: 2)
            part(ctx, UIBezierPath(ovalIn: CGRect(x: 386, y: 212, width: 128, height: 168)), skin, edge: 2)
            ctx.saveGState()
            UIBezierPath(ovalIn: CGRect(x: 386, y: 212, width: 128, height: 168)).addClip()
            ui("#2B1D15").setFill()
            UIBezierPath(rect: CGRect(x: 380, y: 200, width: 140, height: 44)).fill()
            ui("#3A2A20", 0.55).setFill()
            UIBezierPath(ovalIn: CGRect(x: 392, y: 300, width: 116, height: 96)).fill()
            ctx.restoreGState()
            ui("#2B1D15").setFill()
            UIBezierPath(ovalIn: CGRect(x: 380, y: 196, width: 140, height: 62)).fill()
            ui("#5A3A2A", 0.6).setFill()
            UIBezierPath(ovalIn: CGRect(x: 418, y: 280, width: 18, height: 8)).fill()
            UIBezierPath(ovalIn: CGRect(x: 464, y: 280, width: 18, height: 8)).fill()
            // The arm holding the phone across the chest.
            part(ctx, px([(548, 430), (600, 425), (624, 640), (576, 650)], r: 26), top)
            part(ctx, px([(576, 650), (624, 640), (566, 588), (530, 604)], r: 20), o.rolled ? skin : top)
            part(ctx, px([(472, 470), (566, 470), (566, 640), (472, 640)], r: 16), ui("#1A1A1C"), edge: 2)
            ui("#3C3C40").setFill()
            UIBezierPath(ovalIn: CGRect(x: 484, y: 482, width: 22, height: 22)).fill()
            UIBezierPath(ovalIn: CGRect(x: 484, y: 512, width: 22, height: 22)).fill()
            part(ctx, UIBezierPath(ovalIn: CGRect(x: 520, y: 560, width: 56, height: 74)), skin, edge: 2)

            // The mirror's frame around the picture.
            let frame = UIBezierPath(roundedRect: CGRect(x: 22, y: 22, width: 856, height: 1556), cornerRadius: 26)
            frame.lineWidth = 44
            ui("#3B2A1E").setStroke()
            frame.stroke()
            let inner = UIBezierPath(roundedRect: CGRect(x: 46, y: 46, width: 808, height: 1508), cornerRadius: 14)
            inner.lineWidth = 4
            ui("#6E5038").setStroke()
            inner.stroke()
        }
    }

    // MARK: The venue (1024 x 768)

    static func venueBrick() -> CGImage? {
        render(1024, 768, opaque: true) { ctx in
            ui("#5E3424").setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 1024, height: 768))
            var rnd = Seeded(11)
            for row in 0..<17 {
                let y = CGFloat(row) * 36
                let off: CGFloat = row % 2 == 0 ? 0 : -48
                var x = off
                while x < 1024 {
                    let tone = ["#7A4330", "#8A4D36", "#6E3B2A", "#93573E", "#7F4632"][Int(rnd.next() * 5) % 5]
                    ui(tone).setFill()
                    UIBezierPath(roundedRect: CGRect(x: x + 3, y: y + 3, width: 90, height: 30), cornerRadius: 3).fill()
                    x += 96
                }
            }
            // Copper brew tanks.
            for (x, w, top) in [(CGFloat(600), CGFloat(150), CGFloat(250)), (CGFloat(780), CGFloat(170), CGFloat(210))] {
                let tank = UIBezierPath(roundedRect: CGRect(x: x, y: top, width: w, height: 600 - top), cornerRadius: 26)
                ctx.saveGState()
                tank.addClip()
                gradient(ctx, CGRect(x: x, y: top, width: w, height: 600 - top), ["#6E3F1C", "#D4935A", "#B87333", "#5A3216"], vertical: false)
                ctx.restoreGState()
                ui("#3A220F", 0.6).setStroke()
                tank.lineWidth = 3
                tank.stroke()
                ui("#3A220F", 0.35).setFill()
                UIBezierPath(rect: CGRect(x: x, y: top + 70, width: w, height: 5)).fill()
            }
            // Edison bulbs.
            for i in 0..<8 {
                let x = 70 + CGFloat(i) * 120 + rnd.next() * 30
                let y = 130 + rnd.next() * 150
                ui("#1A1210").setStroke()
                let wire = UIBezierPath()
                wire.move(to: CGPoint(x: x, y: 0))
                wire.addLine(to: CGPoint(x: x, y: y - 16))
                wire.lineWidth = 3
                wire.stroke()
                glow(ctx, CGPoint(x: x, y: y), 120, "#FFB54D", 0.42)
                ui("#FFD58A").setFill()
                UIBezierPath(ovalIn: CGRect(x: x - 13, y: y - 16, width: 26, height: 34)).fill()
                ui("#FFF3D6").setFill()
                UIBezierPath(ovalIn: CGRect(x: x - 5, y: y - 6, width: 10, height: 14)).fill()
            }
            // The table, two beers.
            gradient(ctx, CGRect(x: 0, y: 600, width: 1024, height: 168), ["#4A3020", "#24160D"], vertical: true)
            ui("#7A5236", 0.8).setFill()
            ctx.fill(CGRect(x: 0, y: 598, width: 1024, height: 6))
            for gx in [CGFloat(250), 420] {
                let glass = UIBezierPath(roundedRect: CGRect(x: gx, y: 470, width: 84, height: 150), cornerRadius: 10)
                ctx.saveGState()
                glass.addClip()
                gradient(ctx, CGRect(x: gx, y: 470, width: 84, height: 150), ["#F7EFD9", "#E9A23B", "#B5661A"], vertical: true)
                ctx.restoreGState()
                UIColor(white: 1, alpha: 0.35).setFill()
                UIBezierPath(rect: CGRect(x: gx + 10, y: 500, width: 8, height: 100)).fill()
            }
            ui("#FF9A3C", 0.08).setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 1024, height: 768))
            vignette(ctx)
        }
    }

    static func venueTerrace() -> CGImage? {
        render(1024, 768, opaque: true) { ctx in
            gradient(ctx, CGRect(x: 0, y: 0, width: 1024, height: 520), ["#0B1524", "#1C2B44", "#2F3B52"], vertical: true)
            var rnd = Seeded(23)
            // The skyline.
            var x: CGFloat = 0
            while x < 1024 {
                let w = 60 + rnd.next() * 90, h = 80 + rnd.next() * 160
                ui("#0E1520").setFill()
                ctx.fill(CGRect(x: x, y: 470 - h, width: w, height: h + 60))
                for _ in 0..<Int(3 + rnd.next() * 6) {
                    ui("#F3C66B", 0.7).setFill()
                    ctx.fill(CGRect(x: x + 8 + rnd.next() * (w - 20), y: 480 - h + rnd.next() * (h - 30), width: 7, height: 9))
                }
                x += w + 6
            }
            // String lights.
            for (y0, sag) in [(CGFloat(60), CGFloat(80)), (CGFloat(150), CGFloat(60)), (CGFloat(230), CGFloat(50))] {
                let wire = UIBezierPath()
                wire.move(to: CGPoint(x: -20, y: y0))
                wire.addQuadCurve(to: CGPoint(x: 1044, y: y0), controlPoint: CGPoint(x: 512, y: y0 + sag * 2))
                ui("#0A0A0A").setStroke()
                wire.lineWidth = 2
                wire.stroke()
                for i in 0..<26 {
                    let t = CGFloat(i) / 25
                    let px = -20 + 1064 * t
                    let u: CGFloat = 1 - t
                    let low: CGFloat = y0 + sag * 2
                    let b0: CGFloat = u * u * y0
                    let b1: CGFloat = 2 * u * t * low
                    let b2: CGFloat = t * t * y0
                    let py: CGFloat = b0 + b1 + b2
                    glow(ctx, CGPoint(x: px, y: py + 6), 34, "#FFC46B", 0.5)
                    ui("#FFE2A8").setFill()
                    UIBezierPath(ovalIn: CGRect(x: px - 5, y: py, width: 10, height: 13)).fill()
                }
            }
            // The deck, plants, a sofa and a candle.
            gradient(ctx, CGRect(x: 0, y: 520, width: 1024, height: 248), ["#5A4030", "#2E2118"], vertical: true)
            for i in 0..<6 {
                ui("#24180F", 0.5).setFill()
                ctx.fill(CGRect(x: 0, y: 540 + CGFloat(i) * 40, width: 1024, height: 2))
            }
            for (cx, cy, r) in [(CGFloat(40), CGFloat(470), CGFloat(120)), (CGFloat(990), CGFloat(450), CGFloat(140)), (CGFloat(120), CGFloat(560), CGFloat(80))] {
                for k in 0..<9 {
                    let a = CGFloat(k) / 9 * .pi * 2
                    ui(k % 2 == 0 ? "#2F5D3A" : "#3E7A4B").setFill()
                    let ox: CGFloat = cx + cos(a) * r * 0.4 - r * 0.4
                    let oy: CGFloat = cy + sin(a) * r * 0.3 - r * 0.3
                    UIBezierPath(ovalIn: CGRect(x: ox, y: oy, width: r * 0.8, height: r * 0.55)).fill()
                }
            }
            part(ctx, UIBezierPath(roundedRect: CGRect(x: 300, y: 520, width: 440, height: 120), cornerRadius: 30), ui("#8C7B6B"))
            part(ctx, UIBezierPath(roundedRect: CGRect(x: 300, y: 470, width: 440, height: 70), cornerRadius: 26), ui("#9C8B7A"))
            part(ctx, UIBezierPath(roundedRect: CGRect(x: 420, y: 650, width: 200, height: 40), cornerRadius: 8), ui("#3B2A1E"))
            glow(ctx, CGPoint(x: 520, y: 632), 80, "#FFB54D", 0.6)
            ui("#F4E9D8").setFill()
            ctx.fill(CGRect(x: 510, y: 630, width: 20, height: 24))
            ui("#FFD27A").setFill()
            UIBezierPath(ovalIn: CGRect(x: 514, y: 612, width: 12, height: 18)).fill()
            vignette(ctx)
        }
    }

    static func venueBar() -> CGImage? {
        render(1024, 768, opaque: true) { ctx in
            gradient(ctx, CGRect(x: 0, y: 0, width: 1024, height: 768), ["#1E2723", "#151B18"], vertical: true)
            var rnd = Seeded(41)
            // Shelves of bottles.
            for s in 0..<3 {
                let y = 170 + CGFloat(s) * 120
                gradient(ctx, CGRect(x: 60, y: y, width: 904, height: 14), ["#7A5236", "#4A3020"], vertical: true)
                var x: CGFloat = 80
                while x < 940 {
                    let h = 60 + rnd.next() * 40, w = 22 + rnd.next() * 12
                    let tone = ["#8C5A1E", "#2E5B32", "#C9C3B4", "#6B2E1E", "#B8862E"][Int(rnd.next() * 5) % 5]
                    let bottle = UIBezierPath(roundedRect: CGRect(x: x, y: y - h, width: w, height: h - 22), cornerRadius: 6)
                    ui(tone, 0.9).setFill()
                    bottle.fill()
                    ui(tone, 0.9).setFill()
                    UIBezierPath(rect: CGRect(x: x + w * 0.35, y: y - h - 18, width: w * 0.3, height: 26)).fill()
                    UIColor(white: 1, alpha: 0.2).setFill()
                    UIBezierPath(rect: CGRect(x: x + 4, y: y - h + 6, width: 4, height: h - 36)).fill()
                    x += w + 10 + rnd.next() * 8
                }
            }
            // Pendant lamps with light falling on the counter.
            for lx in [CGFloat(220), 512, 804] {
                let cone = UIBezierPath()
                cone.move(to: CGPoint(x: lx - 30, y: 92))
                cone.addLine(to: CGPoint(x: lx + 30, y: 92))
                cone.addLine(to: CGPoint(x: lx + 180, y: 560))
                cone.addLine(to: CGPoint(x: lx - 180, y: 560))
                cone.close()
                ui("#FFC46B", 0.1).setFill()
                cone.fill()
                ui("#0C0C0C").setStroke()
                let wire = UIBezierPath()
                wire.move(to: CGPoint(x: lx, y: 0))
                wire.addLine(to: CGPoint(x: lx, y: 60))
                wire.lineWidth = 3
                wire.stroke()
                let shade1 = UIBezierPath()
                shade1.move(to: CGPoint(x: lx - 14, y: 60))
                shade1.addLine(to: CGPoint(x: lx + 14, y: 60))
                shade1.addLine(to: CGPoint(x: lx + 40, y: 96))
                shade1.addLine(to: CGPoint(x: lx - 40, y: 96))
                shade1.close()
                part(ctx, shade1, ui("#B87333"), edge: 2)
                glow(ctx, CGPoint(x: lx, y: 100), 70, "#FFD27A", 0.7)
            }
            // The counter: a copper top over dark wood, with taps.
            gradient(ctx, CGRect(x: 0, y: 560, width: 1024, height: 40), ["#E0A060", "#9A5A26"], vertical: true)
            gradient(ctx, CGRect(x: 0, y: 600, width: 1024, height: 168), ["#3A2618", "#1A100A"], vertical: true)
            for i in 0..<9 {
                ui("#0E0805", 0.5).setFill()
                ctx.fill(CGRect(x: CGFloat(i) * 118, y: 600, width: 3, height: 168))
            }
            for tx in stride(from: CGFloat(380), through: 640, by: 65) {
                part(ctx, UIBezierPath(roundedRect: CGRect(x: tx, y: 470, width: 14, height: 92), cornerRadius: 6), ui("#C9894E"), edge: 1.5)
                part(ctx, UIBezierPath(roundedRect: CGRect(x: tx - 6, y: 440, width: 26, height: 40), cornerRadius: 8), ui("#2A2A2A"), edge: 1.5)
            }
            vignette(ctx)
        }
    }

    private static func vignette(_ ctx: CGContext) {
        let colors = [UIColor(white: 0, alpha: 0).cgColor, UIColor(white: 0, alpha: 0.45).cgColor] as CFArray
        guard let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0.55, 1]) else { return }
        ctx.drawRadialGradient(g, startCenter: CGPoint(x: 512, y: 384), startRadius: 0, endCenter: CGPoint(x: 512, y: 384), endRadius: 680, options: [.drawsAfterEndLocation])
    }
}

/// A repeatable stream of numbers between 0 and 1, so the drawings come out the same every time.
struct Seeded {
    private var s: UInt64
    init(_ seed: UInt64) { s = seed &* 0x9E37_79B9_7F4A_7C15 &+ 1 }
    mutating func next() -> CGFloat {
        s = s &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return CGFloat((s >> 33) % 10_000) / 10_000
    }
}
