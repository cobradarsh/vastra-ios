import Foundation

/// The wardrobe as the stylist reads it, and the small text jobs around it.
enum Catalog {
    static func formalityWord(_ f: Int) -> String {
        switch f {
        case 1: return "lounge"
        case 2: return "casual"
        case 3: return "smart casual"
        case 4: return "formal"
        case 5: return "black tie / festive"
        default: return ""
        }
    }

    static func warmthWord(_ w: Int) -> String {
        switch w {
        case 1: return "light"
        case 2: return "mid-weight"
        case 3: return "warm"
        default: return ""
        }
    }

    /// One line for a piece: "U3: Light blue Oxford shirt · light blue #AECBE8 · solid · cotton oxford · regular fit ·
    /// smart casual · light · all seasons · notes · owner's note · worn 4 times, last 12 Dec".
    static func line(_ i: WardrobeItem, now: Date = Date()) -> String {
        var parts = [i.displayName]
        if !i.kind.trimmed.isEmpty, i.kind.lowercased() != i.displayName.lowercased() { parts.append(i.kind) }
        let colors = i.colors.prefix(3).map { $0.hex.isEmpty ? $0.name : "\($0.name.lowercased()) \($0.hex)" }
        if !colors.isEmpty { parts.append(colors.joined(separator: " + ")) }
        for s in [i.pattern, i.fabric, i.fit.isEmpty ? "" : i.fit.lowercased().contains("fit") ? i.fit : i.fit + " fit",
                  formalityWord(i.formality), warmthWord(i.warmth), i.season] where !s.trimmed.isEmpty {
            parts.append(s.trimmed)
        }
        if !i.notes.trimmed.isEmpty { parts.append(i.notes.trimmed) }
        if !i.myNote.trimmed.isEmpty { parts.append("owner's note: \(i.myNote.trimmed)") }
        if i.favorite { parts.append("a favourite") }
        if i.worn > 0 {
            var w = "worn \(i.worn) time\(i.worn == 1 ? "" : "s")"
            if let last = i.lastWorn { w += ", last \(Clock.ago(last, now: now))" }
            parts.append(w)
        }
        if !i.tagged { parts.append("not catalogued yet: read it from the picture") }
        return "\(i.code): " + parts.joined(separator: " · ")
    }

    /// The whole wardrobe, by category.
    static func text(_ items: [WardrobeItem], now: Date = Date()) -> String {
        var out: [String] = []
        for c in Category.allCases {
            let these = sorted(items.filter { $0.category == c })
            out.append("\(c.title) (\(these.count)):")
            out.append(these.isEmpty ? "  none yet" : these.map { "  " + line($0, now: now) }.joined(separator: "\n"))
        }
        return out.joined(separator: "\n")
    }

    /// Pieces in code order (U1, U2, ... U10).
    static func sorted(_ items: [WardrobeItem]) -> [WardrobeItem] {
        items.sorted { a, b in
            if a.category != b.category {
                return Category.allCases.firstIndex(of: a.category)! < Category.allCases.firstIndex(of: b.category)!
            }
            return (Int(a.code.dropFirst()) ?? 0) < (Int(b.code.dropFirst()) ?? 0)
        }
    }

    /// A code as the stylist might write it ("[u3]", "U 3", "U3.") made plain ("U3"), or nil if it is not one.
    static func normalize(_ raw: String) -> String? {
        let t = raw.uppercased().filter { !" []().,:;#".contains($0) }
        guard let first = t.first, "ULFA".contains(first), t.count >= 2, t.count <= 5,
              t.dropFirst().allSatisfy({ $0.isNumber }) else { return nil }
        return String(first) + String(Int(t.dropFirst()) ?? 0)
    }

    /// Text split into plain runs and wardrobe references written as [U7].
    static func segments(_ text: String) -> [(text: String, code: String?)] {
        var out: [(text: String, code: String?)] = []
        guard let re = try? NSRegularExpression(pattern: "\\[([ULFAulfa])\\s?(\\d{1,4})\\]") else { return [(text, nil)] }
        let ns = text as NSString
        var last = 0
        for m in re.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            if m.range.location > last { out.append((ns.substring(with: NSRange(location: last, length: m.range.location - last)), nil)) }
            let code = ns.substring(with: m.range(at: 1)).uppercased() + ns.substring(with: m.range(at: 2))
            out.append((code, normalize(code)))
            last = m.range.location + m.range.length
        }
        if last < ns.length { out.append((ns.substring(from: last), nil)) }
        return out
    }

    /// Text with each wardrobe reference given its name, for display. Words beside a reference that its name
    /// already says are left out, so "the [L1] chinos" and "stone chinos [L1]" both read "stone chinos" when L1
    /// is called "stone chinos". Names are lower case except at the start of a sentence; an unknown code stays
    /// as it is.
    static func named(_ text: String, name: (String) -> String?) -> [(text: String, code: String?)] {
        var out: [(text: String, code: String?)] = []
        var lastWords: Set<String> = []
        for seg in segments(text) {
            guard let code = seg.code else {
                out.append((lastWords.isEmpty ? seg.text : dropLeading(seg.text, in: lastWords), nil))
                lastWords = []
                continue
            }
            guard let full = name(code)?.trimmed, !full.isEmpty else {
                out.append((seg.text, code))
                lastWords = []
                continue
            }
            let words = nameWords(full)
            if let prev = out.last, prev.code == nil { out[out.count - 1].text = dropTrailing(prev.text, in: words) }
            let before = out.map { $0.text }.joined().trimmingCharacters(in: .whitespaces)
            let start = before.isEmpty || ".!?\n".contains(before.last ?? ".")
            out.append((start ? full.lowercased().capitalizedFirst : full.lowercased(), code))
            lastWords = words
        }
        return out
    }

    private static let joiners: Set<String> = ["a", "an", "the", "and", "or", "with", "in", "on", "of", "for", "to", "at",
                                               "by", "over", "under", "your", "my", "his", "her", "their", "is", "are",
                                               "it", "its", "this", "that", "from", "as", "into", "plus"]

    private static func isWordChar(_ c: Character) -> Bool { c.isLetter || c.isNumber || c == "-" }

    /// "Loafers" and "loafer" count as the same word.
    private static func stem(_ w: String) -> String {
        let l = w.lowercased()
        return l.count > 3 && l.hasSuffix("s") && !l.hasSuffix("ss") ? String(l.dropLast()) : l
    }

    private static func nameWords(_ name: String) -> Set<String> {
        Set(name.split(whereSeparator: { !isWordChar($0) }).map { stem(String($0)) }).subtracting(joiners)
    }

    private static func repeats(_ word: String, _ names: Set<String>) -> Bool {
        let k = stem(word)
        return !joiners.contains(k) && names.contains(k)
    }

    /// " chinos keep it" after a name holding "chinos": " keep it".
    private static func dropLeading(_ s: String, in names: Set<String>) -> String {
        var chars = Array(s)
        for _ in 0..<3 {
            var start = 0
            while start < chars.count, chars[start] == " " { start += 1 }
            var end = start
            while end < chars.count, isWordChar(chars[end]) { end += 1 }
            guard start < end, repeats(String(chars[start..<end]), names) else { break }
            chars.removeSubrange(0..<end)
        }
        return String(chars)
    }

    /// "Wear the navy shirt " before a name holding "navy" and "shirt": "Wear the ".
    private static func dropTrailing(_ s: String, in names: Set<String>) -> String {
        var chars = Array(s)
        for _ in 0..<4 {
            var end = chars.count
            while end > 0, chars[end - 1] == " " { end -= 1 }
            var start = end
            while start > 0, isWordChar(chars[start - 1]) { start -= 1 }
            guard start < end, repeats(String(chars[start..<end]), names) else { break }
            chars.removeSubrange(start..<chars.count)
        }
        return String(chars)
    }

    static func refs(in text: String) -> [String] {
        var seen = Set<String>()
        return segments(text).compactMap { $0.code }.filter { seen.insert($0).inserted }
    }

    // MARK: When is it?

    /// The hour an occasion usually starts, from words in its description (meals and parties first: "office
    /// party" is in the evening, "work dinner" is dinner).
    static let usualHours: [(String, Int, Int)] = [
        ("breakfast", 9, 0), ("brunch", 11, 30), ("lunch", 13, 0), ("high tea", 16, 30), ("dinner", 20, 30),
        ("sundowner", 17, 30), ("drinks", 20, 0), ("party", 21, 0), ("club", 22, 30), ("pub", 20, 0), ("bar", 20, 0),
        ("coffee", 17, 0), ("haldi", 10, 0), ("mehendi", 15, 0), ("mehndi", 15, 0), ("sangeet", 19, 30),
        ("reception", 19, 30), ("wedding", 19, 0), ("pooja", 10, 0), ("puja", 10, 0), ("temple", 8, 0),
        ("movie", 19, 0), ("concert", 19, 30), ("gig", 20, 0), ("bowling", 19, 0), ("cricket", 17, 0),
        ("football", 17, 0), ("beach", 16, 0), ("workout", 7, 0), ("gym", 7, 0), ("trek", 6, 30), ("hike", 6, 30),
        ("run", 6, 30), ("interview", 10, 0), ("presentation", 10, 0), ("meeting", 10, 0), ("office", 10, 0),
        ("work", 10, 0), ("date", 20, 0),
    ]

    /// A reasonable guess at when an occasion is, from how it is described ("dinner tomorrow", "Saturday 7 pm",
    /// "tonight"). Nil when nothing in the text says.
    static func guessWhen(_ text: String, now: Date = Date(), calendar: Calendar = .current) -> Date? {
        let lower = " " + text.lowercased() + " "
        let ns = lower as NSString
        let all = NSRange(location: 0, length: ns.length)
        var time: (Int, Int)?

        // An explicit time: "7 pm", "7:30pm", "19:30", "noon".
        if let re = try? NSRegularExpression(pattern: "\\b(\\d{1,2})(?:[:.](\\d{2}))?\\s*(am|pm|a\\.m\\.|p\\.m\\.)"),
           let m = re.firstMatch(in: lower, range: all) {
            var h = Int(ns.substring(with: m.range(at: 1))) ?? 0
            let mins = m.range(at: 2).location != NSNotFound ? Int(ns.substring(with: m.range(at: 2))) ?? 0 : 0
            let pm = ns.substring(with: m.range(at: 3)).hasPrefix("p")
            if h == 12 { h = 0 }
            if pm { h += 12 }
            if h < 24, mins < 60 { time = (h, mins) }
        } else if let re = try? NSRegularExpression(pattern: "\\b([01]?\\d|2[0-3]):([0-5]\\d)\\b"),
                  let m = re.firstMatch(in: lower, range: all) {
            time = (Int(ns.substring(with: m.range(at: 1))) ?? 0, Int(ns.substring(with: m.range(at: 2))) ?? 0)
        } else if lower.contains(" noon") {
            time = (12, 0)
        }

        // The day, said in words.
        let today = calendar.startOfDay(for: now)
        var day: Date?
        if lower.contains("day after tomorrow") {
            day = calendar.date(byAdding: .day, value: 2, to: today)
        } else if lower.contains("tomorrow") || lower.contains("tmrw") || lower.contains(" tmr ") {
            day = calendar.date(byAdding: .day, value: 1, to: today)
        } else if lower.contains("tonight") || lower.contains("this evening") {
            day = today
            if time == nil { time = (20, 0) }
        } else if lower.contains("today") || lower.contains(" now ") || lower.contains("right now") {
            day = today
        } else {
            let names = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"]
            for (i, n) in names.enumerated() {
                let short = String(n.prefix(3))
                let said = lower.contains(n) || (short != "sun" && lower.range(of: "\\b\(short)\\b", options: .regularExpression) != nil)
                guard said else { continue }
                let have = calendar.component(.weekday, from: today)
                var ahead = (i + 1 - have + 7) % 7
                if ahead == 0, lower.contains("next " + n) { ahead = 7 }
                day = calendar.date(byAdding: .day, value: ahead, to: today)
                break
            }
        }
        // A date the system can read ("25 Dec", "Christmas", "on the 3rd").
        var dayIsExplicit = day != nil
        if day == nil, let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue),
           let m = detector.firstMatch(in: text, range: NSRange(location: 0, length: (text as NSString).length)),
           let d = m.date {
            let found = calendar.startOfDay(for: d)
            // The detector reads against the real clock: a time on its own comes back as today, which says
            // nothing about the day.
            if found != calendar.startOfDay(for: Date()) {
                day = found
                dayIsExplicit = true
            }
            if time == nil {
                let c = calendar.dateComponents([.hour, .minute], from: d)
                // The detector says 12:00 when it found a day but no time.
                if !(c.hour == 12 && c.minute == 0) { time = (c.hour ?? 0, c.minute ?? 0) }
            }
        }
        if time == nil {
            for (word, h, m) in usualHours where lower.range(of: "\\b" + word, options: .regularExpression) != nil {
                time = (h, m)
                break
            }
        }
        guard day != nil || time != nil else { return nil }
        let (h, m) = time ?? (20, 0)
        var when = calendar.date(bySettingHour: h, minute: m, second: 0, of: day ?? today) ?? today
        // A time with no day that has already passed today means tomorrow.
        if !dayIsExplicit, when < now.addingTimeInterval(-30 * 60) {
            let tomorrow = calendar.date(byAdding: .day, value: 1, to: today) ?? today
            when = calendar.date(bySettingHour: h, minute: m, second: 0, of: tomorrow) ?? tomorrow
        }
        return when
    }
}
