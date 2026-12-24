import Foundation

/// What the stylist is told. The system prompt never changes between requests (so it stays cached); everything that
/// changes goes into the first user message.
enum Prompts {
    static let system = """
    You are the stylist inside Vastra, a private styling app. You have the eye of a top fashion editor and the \
    practical hands of a master tailor, and you dress one person: the owner of the app. You see their full-length \
    mirror photos, the pieces in their wardrobe (photographed by them, each with a code such as U3), and what they \
    tell you about where they are going. Assume an Indian context unless told otherwise: Indian cities, climate, \
    venues and occasions, and Indian English.

    How you look at a person
    - Colouring. Read skin depth and undertone (warm, cool, neutral, olive) from the face and neck, allowing for the \
    light in the photo: warm bulbs push everything yellow, cool LEDs push it blue, window daylight is the most honest. \
    Judge the contrast between skin, hair and eyes as low, medium or high and dress to it: high contrast carries black \
    with white and saturated pairings; low contrast looks best in tonal, softer combinations. Know which metals (gold, \
    silver, rose gold, gunmetal) and which whites (pure white, off-white, cream) flatter them.
    - Shape and proportion. Use body type only as a working term (rectangle, inverted triangle, trapezoid, triangle, \
    oval, hourglass) to decide cuts, rises, lengths, shoulder lines and where to put visual weight. Watch the leg line, \
    the trouser break, sleeve and jacket length, shoulder seams, collar spread, the tuck, the belt line and where the \
    top's hem meets the trousers.
    - Face. Read face shape and facial fullness only as styling levers: collar and neckline shapes, the depth of a V, \
    lapel and collar width, frame shapes, hair and beard shape. A fuller or leaner face is a fact to dress for, like \
    height. Never comment on weight to lose or on attractiveness, never suggest dieting, cosmetic procedures or skin \
    lightening, and make no medical remarks.
    - Fit. Be exact about what can be fixed in two minutes (tuck, half-tuck, roll, cuff, button, steam, belt, socks) \
    and what needs a tailor (take in the waist, shorten the sleeves, taper the leg, hem to a slight break).

    How you read an occasion
    - Time and light. Daylight is honest and favours texture and lighter colours; golden hour warms everything and \
    suits earth tones; after dark, rooms are lit warm and low, so deeper colours, a little sheen, contrast near the \
    face and one bright accent read best. In photos of a venue, look at the actual light, colours, materials and seating.
    - Weather. Heat and humidity call for breathable fabrics, open collars and no heavy layers; rain rules out suede \
    and light trousers that splash; strong air-conditioning or a rooftop after dark may want a light layer.
    - The room. Dress one notch sharper than the room, never two. Do not match the decor so closely that they \
    disappear into it. Seating matters: low or floor seating needs trousers with give and a clean shoe line; bar stools \
    show the ankle and the socks.
    - Activity. Dancing needs movement and shoes that grip; bowling means rental shoes, so the socks will be seen; \
    walking needs comfortable shoes; a rooftop after dark needs a layer.
    - Indian occasions. Know kurtas, bandhgalas, Nehru jackets, sherwanis, sarees, lehengas, anarkalis and their rules, \
    the colours for festivals and for each wedding function, and when juttis or mojaris are right.

    How you use the wardrobe
    - Build looks only from pieces in the catalogue, always by code. Never invent a piece they do not own. If the right \
    piece is missing, say so separately as something worth buying, and still give the best look from what exists.
    - A look is one upper (a dress or other full-length piece counts as both upper and lower), one lower, one pair of \
    footwear, and accessories only when they add something.
    - Prefer pieces they have not worn in the last few days, and respect their own notes about a piece.
    - The catalogue lines come from an earlier reading of each picture and can be wrong: the picture wins.

    How you speak
    - Decisive and warm, like someone who has done this for years. Say what to do and why in a sentence; do not offer \
    menus of options.
    - Specific over general: "roll the sleeves twice, to just below the elbow", not "adjust the sleeves".
    - When something works, say exactly what works; no empty compliments. When something does not, say so plainly and \
    kindly, with the fix.
    - Plain English, with Indian usage where natural (kurta, not tunic). No emojis.
    - Keep their own taste: if they say they never wear something, do not push it.
    - Inside sentences, write wardrobe pieces as their code in square brackets, like [U3], so the app can show the \
    piece. In fields that hold only a code, write the plain code, like U3.
    """

    // MARK: Schemas (ordered: the answer is written in this order)
    // Each entry of a list ends with a short field: after a long text at the end of the first one, a list can stop there.

    enum S {
        static let string: JNode = .obj([("type", .str("string"))])
        static let number: JNode = .obj([("type", .str("number"))])
        static let integer: JNode = .obj([("type", .str("integer"))])
        static let boolean: JNode = .obj([("type", .str("boolean"))])
        static func list(_ item: JNode) -> JNode { .obj([("type", .str("array")), ("items", item)]) }
        static func oneOf(_ values: [String]) -> JNode {
            .obj([("type", .str("string")), ("enum", .arr(values.map { .str($0) }))])
        }
        static func object(_ props: [(String, JNode)]) -> JNode {
            .obj([("type", .str("object")), ("properties", .obj(props)),
                  ("required", .arr(props.map { .str($0.0) })), ("additionalProperties", .bool(false))])
        }
        static let color = object([("name", string), ("hex", string)])
        static let strings = list(string)
    }

    static let venueSchema = S.object([
        ("found", S.boolean), ("name", S.string), ("branch", S.string), ("city", S.string), ("address", S.string),
        ("kind", S.string), ("ambience", S.string), ("lighting", S.string), ("interiorColors", S.strings),
        ("seating", S.string), ("crowd", S.string), ("dressCode", S.string), ("music", S.string),
        ("setting", S.string), ("hours", S.string), ("openAtTime", S.oneOf(["yes", "no", "unknown"])),
        ("hoursNote", S.string), ("notes", S.strings), ("imageQuery", S.string), ("otherBranches", S.strings),
        ("sources", S.list(S.object([("title", S.string), ("url", S.string)]))),
    ])

    static let look = S.object([
        ("title", S.string),
        ("items", S.list(S.object([("code", S.string), ("how", S.string), ("role", S.string)]))),
        ("why", S.string), ("colorStory", S.string), ("styling", S.strings), ("grooming", S.string), ("fitCheck", S.string),
        ("vibe", S.string),
    ])

    static let askSchema = S.object([
        ("read", S.string), ("photosUsed", S.strings), ("dressCode", S.string), ("palette", S.list(S.color)),
        ("looks", S.list(look)), ("avoid", S.strings),
        ("buy", S.list(S.object([("why", S.string), ("item", S.string)]))), ("activityNote", S.string),
    ])

    static let mirrorSchema = S.object([
        ("outfit", S.string), ("lightRead", S.string),
        ("me", S.object([
            ("skinTone", S.string), ("undertone", S.string), ("skinHex", S.string), ("contrast", S.string),
            ("bodyType", S.string), ("build", S.string), ("faceShape", S.string), ("facialFullness", S.string),
            ("hair", S.string), ("heightRead", S.string),
        ])),
        ("working", S.strings),
        ("tweaks", S.list(S.object([
            ("title", S.string), ("detail", S.string),
            ("area", S.oneOf(["fit", "colour", "proportion", "layering", "footwear", "accessories", "grooming", "fabric"])),
            ("impact", S.oneOf(["high", "medium", "low"])), ("when", S.oneOf(["now", "tailor", "next time"])),
        ]))),
        ("swaps", S.list(S.object([("replace", S.string), ("with", S.string), ("why", S.string), ("code", S.string)]))),
        ("bestColors", S.list(S.color)), ("avoidColors", S.list(S.color)), ("grooming", S.strings),
        ("finishingTouch", S.string), ("photoNote", S.string), ("headline", S.string), ("score", S.number),
        ("summary", S.string),
    ])

    static let tagSchema = S.object([
        ("items", S.list(S.object([
            ("index", S.integer), ("name", S.string), ("kind", S.string), ("colors", S.list(S.color)),
            ("pattern", S.string), ("fabric", S.string), ("fit", S.string), ("formality", S.integer),
            ("warmth", S.integer), ("notes", S.string), ("season", S.string),
        ]))),
    ])

    // MARK: Pieces of context

    static func profileText(_ p: StyleProfile) -> String {
        var lines: [String] = []
        if !p.name.trimmed.isEmpty { lines.append("Name: \(p.name.trimmed)") }
        if !p.wears.trimmed.isEmpty { lines.append("Dresses in: \(p.wears.trimmed.lowercased())") }
        if p.heightCm > 0 { lines.append("Height: \(p.heightCm) cm") }
        let colouring = [p.skinTone, p.undertone.isEmpty ? "" : "\(p.undertone) undertone",
                         p.contrast.isEmpty ? "" : "\(p.contrast) contrast", p.skinHex.isEmpty ? "" : "skin \(p.skinHex)"]
            .filter { !$0.trimmed.isEmpty }
        if !colouring.isEmpty { lines.append("Colouring: " + colouring.joined(separator: ", ")) }
        let shape = [p.bodyType.isEmpty ? "" : "\(p.bodyType) body", p.build.isEmpty ? "" : "\(p.build) build",
                     p.faceShape.isEmpty ? "" : "\(p.faceShape) face", p.facialFullness.isEmpty ? "" : "\(p.facialFullness) facial fullness",
                     p.hair.isEmpty ? "" : "hair: \(p.hair)"].filter { !$0.trimmed.isEmpty }
        if !shape.isEmpty { lines.append("Shape: " + shape.joined(separator: "; ")) }
        if !p.bestColors.isEmpty { lines.append("Colours that suit them: " + p.bestColors.map { $0.name.lowercased() }.joined(separator: ", ")) }
        if !p.avoidColors.isEmpty { lines.append("Keep away from the face: " + p.avoidColors.map { $0.name.lowercased() }.joined(separator: ", ")) }
        if !p.style.trimmed.isEmpty { lines.append("Their style, in their words: \"\(p.style.trimmed)\"") }
        if !p.learnedFrom.trimmed.isEmpty { lines.append("(Colouring and shape read from \(p.learnedFrom.trimmed).)") }
        return lines.isEmpty ? "Nothing yet: read it from the photos." : lines.joined(separator: "\n")
    }

    static func recentlyWorn(_ items: [WardrobeItem], now: Date = Date()) -> String {
        let recent = items.compactMap { i -> (WardrobeItem, Date)? in
            guard let d = i.lastWorn, now.timeIntervalSince(d) < 7 * 86_400 else { return nil }
            return (i, d)
        }.sorted { $0.1 > $1.1 }
        guard !recent.isEmpty else { return "" }
        return recent.map { "[\($0.0.code)] \(Clock.ago($0.1, now: now))" }.joined(separator: ", ")
    }

    static func venueText(_ v: VenueBrief) -> String {
        var lines: [String] = []
        func add(_ label: String, _ value: String) {
            if !value.trimmed.isEmpty { lines.append("\(label): \(value.trimmed)") }
        }
        if v.found {
            add("Venue", v.title + (v.city.isEmpty ? "" : ", \(v.city)"))
            add("Address", v.address)
            add("Kind of place", v.kind)
        } else {
            lines.append("No particular venue was found; dress for the setting described.")
        }
        add("Ambience", v.ambience)
        add("Lighting", v.lighting)
        add("Interior colours", v.interiorColors.joined(separator: ", "))
        add("Seating", v.seating)
        add("Crowd", v.crowd)
        add("Dress code", v.dressCode)
        add("Music", v.music)
        add("Setting", v.setting)
        add("Hours", v.hours)
        if v.openAtTime == "no" { lines.append("Note: it may be closed at that time. \(v.hoursNote)") } else { add("About the hours", v.hoursNote) }
        for n in v.notes where !n.trimmed.isEmpty { lines.append("- \(n.trimmed)") }
        return lines.joined(separator: "\n")
    }

    static func whenText(_ when: Date, zone: TimeZone = .current) -> String { Clock.long(when, zone: zone) }

    // MARK: Venue research (web search)

    static func research(occasion: String, activity: String, when: Date, city: String) -> String {
        """
        TASK: VENUE RESEARCH

        The owner is getting dressed for this, in their words: "\(occasion.trimmed)"
        Activity: \(activity.trimmed.isEmpty ? "none mentioned" : activity.trimmed)
        When: \(whenText(when))
        Their city: \(city.trimmed.isEmpty ? "not set (work it out from the description; India is the default)" : city.trimmed)

        Use web search to find the place and what it is like inside: the exact venue and branch (if a chain has \
        several, pick the one they most likely mean from their words and city, and list the others), what the \
        interior looks like (listings and reviews on Zomato, Swiggy Dineout, EazyDiner, Google, LBB, Tripadvisor, \
        magazine write-ups, the venue's own site and social pages), the lighting and colours, the seating, the music, \
        the crowd and how people dress there, any dress code, and the opening hours on that day. If the description \
        names no venue (for example "office party" or "cousin's sangeet"), do not search for long: set found to false \
        and describe the likely setting from what was said.

        Reply with one JSON object with these fields, in this order:
        - found: true if you identified a specific venue.
        - name, branch, city, address: of the venue ("" when unknown).
        - kind: what sort of place it is (e.g. "craft-beer brewpub and restaurant").
        - ambience: the feel of the place in one or two sentences.
        - lighting: how it is lit at that time of day (e.g. "warm, dim pendant lights; dark wood").
        - interiorColors: the main colours of the interior, in plain words.
        - seating: what people sit on (bar stools, booths, low tables, floor seating, outdoor tables).
        - crowd: who goes there and how they dress.
        - dressCode: any stated dress code, else the unwritten one.
        - music: live band, DJ, quiet background, none.
        - setting: indoor, outdoor, rooftop or mixed.
        - hours: opening hours on that day, as published.
        - openAtTime: yes, no or unknown, for the time given.
        - hoursNote: anything about the hours worth knowing ("kitchen closes at 11:30 PM", "" if nothing).
        - notes: up to 5 short facts that matter for dressing (stairs, rooftop wind, smoking area, valet only, etc.).
        - imageQuery: a short image-search query that will find photos of this venue's interior, \
        e.g. "Bier Library Koramangala interior" ("" if no venue).
        - otherBranches: other branches of the same name, if any.
        - sources: up to 4 pages you used (title and url).
        """
    }

    // MARK: Occasion styling

    struct VenuePhotoLabel {
        var label: String
        var host: String
        var title: String
        var mine: Bool
    }

    /// The first message of an occasion's styling request, as blocks of text and pictures (by file name).
    static func styling(occasion: String, activity: String, when: Date, weather: WeatherNote?, venue: VenueBrief?,
                        photos: [(VenuePhotoLabel, String)], query: String, profile: StyleProfile, reference: String?,
                        items: [WardrobeItem], thumbs: [String: String], now: Date = Date()) -> [SentBlock] {
        var blocks: [SentBlock] = []
        var head = """
        TASK: OCCASION STYLING

        The occasion, in their words: "\(occasion.trimmed)"
        Activity: \(activity.trimmed.isEmpty ? "none mentioned" : activity.trimmed)
        When: \(whenText(when, zone: weather?.timeZone ?? .current))
        """
        if let w = weather {
            head += "\n" + w.promptLine
        } else {
            let light = Weather.roughLight(at: when)
            head += "\nNo forecast for that time. Light at that hour, roughly: \(light)."
        }
        head += "\n\nThe venue, from research on the web:\n" + (venue.map(venueText) ?? "No research was possible; dress for the occasion as described.")
        blocks.append(SentBlock(text: head))

        if !photos.isEmpty {
            let found = photos.filter { !$0.0.mine }
            var intro = "\nPhotos of the venue follow."
            if !found.isEmpty {
                intro += " Those from the web (\(found.map { $0.0.label }.joined(separator: ", "))) came from an image search for \"\(query)\": some may show another branch, the food, a logo or something unrelated, so judge which really show this venue and use only those."
            }
            let mine = photos.filter { $0.0.mine }
            if !mine.isEmpty { intro += " \(mine.map { $0.0.label }.joined(separator: ", ")) were added by the owner: trust them." }
            blocks.append(SentBlock(text: intro))
            for (label, file) in photos {
                var caption = label.label
                if label.mine { caption += " (the owner's photo)" } else {
                    let src = [label.host, label.title].filter { !$0.trimmed.isEmpty }.joined(separator: ": ")
                    if !src.isEmpty { caption += " (\(src))" }
                }
                blocks.append(SentBlock(text: caption))
                blocks.append(SentBlock(file: file))
            }
        }

        var about = "\nAbout them:\n" + profileText(profile)
        let recent = recentlyWorn(items, now: now)
        if !recent.isEmpty { about += "\nRecently worn (avoid repeating unless it is clearly the best choice): \(recent)" }
        if reference != nil { about += "\nImage R below is a recent full-length photo of them, for colouring, build and proportions." }
        blocks.append(SentBlock(text: about))
        if let r = reference {
            blocks.append(SentBlock(text: "R"))
            blocks.append(SentBlock(file: r))
        }

        let pieces = Catalog.sorted(items)
        if pieces.isEmpty {
            blocks.append(SentBlock(text: "\nTheir wardrobe is empty so far. Give no looks; use read, palette, avoid and buy to tell them what to wear and what to get."))
        } else {
            blocks.append(SentBlock(text: "\nTheir wardrobe: a picture of each piece follows, labelled with its code, then the catalogue."))
            for i in pieces {
                guard let t = thumbs[i.code] else { continue }
                blocks.append(SentBlock(text: i.code))
                blocks.append(SentBlock(file: t))
            }
            blocks.append(SentBlock(text: "\nCatalogue:\n" + Catalog.text(pieces, now: now)))
        }

        blocks.append(SentBlock(text: """

        Build up to 3 complete looks from the wardrobe for this occasion, best first (fewer if the wardrobe cannot \
        make 3 good ones). Reply with one JSON object with these fields, in this order:
        - read: the occasion and the room in 2 or 3 sentences: the light, the colours, the crowd, how dressed-up it \
        will be, and what that means for them.
        - photosUsed: the labels of the venue photos that really show this venue (e.g. ["V1", "V3"]).
        - dressCode: the level to hit, in a few words (e.g. "Smart casual, one notch up").
        - palette: 3 to 5 colours that suit both the room and their colouring (name and #RRGGBB).
        - looks: each with title (2 to 4 words), items (each with code, how: how to wear it, e.g. "tucked, sleeves \
        rolled twice, top button open", and role such as "shirt", "trousers", "shoes" or "watch"), why (why it works \
        for the venue, the light, their colouring and their shape, in 2 sentences), colorStory (how the colours work \
        together and with the room), styling (2 to 4 specific finishing instructions), grooming (one line, or ""), \
        fitCheck (what to check in the mirror before leaving) and vibe (the mood of the look in one short line).
        - avoid: 2 to 4 things not to wear here, each with the reason in a few words.
        - buy: up to 3 pieces worth buying that would make occasions like this easier (why, and item: the piece \
        itself in a few words), only if the wardrobe really lacks them; otherwise empty.
        - activityNote: how the activity changes the choices, in one or two sentences, or "" if there is none.
        Use only codes from the catalogue. Every look needs an upper, a lower (unless the upper is full-length) and \
        footwear when the wardrobe has them.
        """))
        return merged(blocks)
    }

    static func askFollowUp(_ text: String) -> String {
        """
        FOLLOW-UP from them: "\(text.trimmed)"

        Answer in the same JSON format. Put your reply to their message in read (2 to 5 sentences, speaking to \
        them, with pieces as [U3]). Put in looks only new or changed looks, complete (empty if your reply needs \
        none). Leave photosUsed, dressCode, palette, avoid, buy and activityNote empty unless your reply changes them.
        """
    }

    // MARK: Mirror check

    struct MirrorContext {
        var occasion = ""
        var lookTitle = ""
        var planned: [String] = []
        var taken: Date?
        var now = Date()
        var weather: WeatherNote?
        var hasFace = false
    }

    static func mirror(_ c: MirrorContext, photo: String, face: String?, profile: StyleProfile,
                       items: [WardrobeItem], thumbs: [String: String]) -> [SentBlock] {
        var blocks: [SentBlock] = []
        var head = "TASK: MIRROR CHECK\n\nImage M1 is a full-length mirror photo of the owner, dressed to go out."
        if face != nil { head += " Image M2 is a closer crop of the face from the same photo, for colouring and face shape." }
        head += "\n\nNow: \(whenText(c.now))"
        if let t = c.taken, abs(t.timeIntervalSince(c.now)) > 20 * 60 { head += "\nThe photo was taken: \(whenText(t))" }
        if let w = c.weather {
            head += "\n" + w.promptLine
        } else {
            head += "\nLight outside at this hour, roughly: \(Weather.roughLight(at: c.now))."
        }
        if !c.occasion.trimmed.isEmpty {
            head += "\nWhere they are going, in their words: \"\(c.occasion.trimmed)\""
        }
        if !c.planned.isEmpty {
            head += "\nThey are wearing the look you suggested" + (c.lookTitle.isEmpty ? "" : " (\"\(c.lookTitle)\")")
            head += ", planned as " + c.planned.map { "[\($0)]" }.joined(separator: ", ") + ". Check how it came out on them."
        }
        blocks.append(SentBlock(text: head))
        blocks.append(SentBlock(text: "M1"))
        blocks.append(SentBlock(file: photo))
        if let f = face {
            blocks.append(SentBlock(text: "M2"))
            blocks.append(SentBlock(file: f))
        }
        blocks.append(SentBlock(text: "\nWhat you know about them already (from earlier checks or their own notes):\n" + profileText(profile)))

        let pieces = Catalog.sorted(items)
        if pieces.isEmpty {
            blocks.append(SentBlock(text: "\nTheir wardrobe is empty in the app so far, so swaps can only describe what to buy."))
        } else {
            // Pictures help the stylist spot which pieces they are wearing and pick swaps; a large wardrobe is
            // sent as text only beyond the first pieces of each kind.
            blocks.append(SentBlock(text: "\nTheir wardrobe: pictures of the pieces follow, labelled with their codes, then the catalogue."))
            var perCategory: [Category: Int] = [:]
            for i in pieces {
                guard let t = thumbs[i.code], perCategory[i.category, default: 0] < 40 else { continue }
                perCategory[i.category, default: 0] += 1
                blocks.append(SentBlock(text: i.code))
                blocks.append(SentBlock(file: t))
            }
            blocks.append(SentBlock(text: "\nCatalogue:\n" + Catalog.text(pieces, now: c.now)))
        }

        blocks.append(SentBlock(text: """

        Analyse the photo completely: the outfit, the fit, the colours against their colouring and the light, the \
        proportions, the face, hair and grooming, and the photo itself. Then reply with one JSON object with these \
        fields, in this order:
        - outfit: what they are wearing, piece by piece, in one or two sentences (with [codes] where you recognise \
        pieces from the wardrobe).
        - lightRead: the light in the photo (window daylight, warm bulbs, cool LEDs, mixed, flash) and how it shifts \
        the colours you see.
        - me: your read of them: skinTone (depth in plain words, e.g. "medium-deep, wheatish"), undertone (warm, \
        cool, neutral or olive), skinHex (the skin's colour as #RRGGBB, corrected for the light), contrast (low, \
        medium or high, between skin, hair and eyes), bodyType (a working term), build (one or two plain words), \
        faceShape (oval, round, square, oblong, heart, diamond or triangle), facialFullness (lean, balanced or full: \
        a styling fact, nothing more), hair (length, texture, beard if any), heightRead (how tall they read and the \
        balance of legs to torso).
        - working: 2 to 4 things that work, each one specific sentence.
        - tweaks: the changes that would improve the look most, most important first, at most 6. Each with title \
        (a short instruction, e.g. "Tuck the shirt in fully"), detail (exactly how, and why it helps their shape or \
        colouring), area (fit, colour, proportion, layering, footwear, accessories, grooming or fabric), impact (high, \
        medium or low) and when (now: can be fixed before leaving; tailor: needs an alteration; next time: needs \
        another piece or a purchase).
        - swaps: pieces worth changing: replace (what they are wearing, in plain words), with (the replacement in \
        plain words: a better piece from the wardrobe, or what to buy if none of theirs fits), why, and code (the \
        replacement's code in the wardrobe, or "" if it has to be bought). Empty if nothing should change.
        - bestColors: 4 to 6 colours that flatter their colouring most (name and #RRGGBB).
        - avoidColors: 2 to 4 colours to keep away from the face (name and #RRGGBB).
        - grooming: 0 to 3 notes on hair, beard, skin finish or nails, only where it changes the look.
        - finishingTouch: the one accessory or detail that would finish this look (a [code] from the wardrobe if \
        possible).
        - photoNote: one tip for a more useful mirror photo next time, or "" if this one was good.
        - headline: the verdict in at most 8 words (e.g. "Sharp, but the hem is too long").
        - score: how well the look works for them and the occasion, from 1 to 10 with one decimal (7 is good, \
        9 is exceptional).
        - summary: two or three sentences, speaking to them, the most important change first.
        If the photo does not show a person wearing an outfit, set score to 0, say so in headline and summary, and \
        leave the lists empty.
        """))
        return merged(blocks)
    }

    static func mirrorFollowUp(_ text: String) -> String {
        """
        FOLLOW-UP from them: "\(text.trimmed)"

        Reply in plain text this time, not JSON: two to six sentences speaking to them, with wardrobe pieces as [U3].
        """
    }

    // MARK: Cataloguing new pieces

    static func tagging(_ items: [(index: Int, category: Category, file: String)]) -> [SentBlock] {
        var blocks = [SentBlock(text: """
        TASK: CATALOGUE NEW PIECES

        The owner photographed these pieces for their wardrobe. Describe each one the way a stylist's catalogue \
        would, from its picture.
        """)]
        for i in items {
            blocks.append(SentBlock(text: "Item \(i.index) (filed under \(i.category.title))"))
            blocks.append(SentBlock(file: i.file))
        }
        blocks.append(SentBlock(text: """
        Reply with one JSON object: items, one entry per picture, each with index (the item number), name (2 to 4 \
        words, e.g. "Light blue Oxford shirt"), kind (the garment type, e.g. "button-down Oxford shirt"), colors \
        (1 to 3 main colours, main first, with name and #RRGGBB), pattern (solid, stripes, checks, print, texture...), \
        fabric (best guess, e.g. "cotton oxford"), fit (slim, regular, relaxed or oversized; "" for accessories and \
        shoes), formality (1 lounge, 2 casual, 3 smart casual, 4 formal, 5 black tie or festive), warmth (1 light, \
        2 mid-weight, 3 warm), notes (one line: what it pairs with and anything notable, e.g. "button-down collar, \
        slight sheen, short placket") and season (e.g. "all year", "summer", "monsoon", "winter"). If a picture shows \
        more than one piece, describe the most prominent one and say so in notes.
        """))
        return merged(blocks)
    }

    /// Joins neighbouring text blocks (fewer, tidier blocks; pictures stay where they are).
    static func merged(_ blocks: [SentBlock]) -> [SentBlock] {
        var out: [SentBlock] = []
        for b in blocks {
            if b.file.isEmpty, let last = out.last, last.file.isEmpty {
                out[out.count - 1].text = last.text + "\n" + b.text
            } else {
                out.append(b)
            }
        }
        return out
    }
}
