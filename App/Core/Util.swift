import Foundation

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
    var nilIfEmpty: String? { let t = trimmed; return t.isEmpty ? nil : t }

    /// The first letter in upper case, the rest left alone ("navy blazer" -> "Navy blazer").
    var capitalizedFirst: String {
        guard let f = first else { return self }
        return f.uppercased() + dropFirst()
    }
}

extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}

/// Reading loosely typed JSON (answers from the API, other web services) without failing on an odd field.
enum J {
    static func str(_ v: Any?) -> String {
        if let s = v as? String { return s.trimmed }
        if let n = v as? NSNumber { return n.stringValue }
        return ""
    }

    static func num(_ v: Any?) -> Double? {
        if let n = v as? NSNumber { return n.doubleValue }
        if let s = v as? String { return Double(s.trimmed.replacingOccurrences(of: ",", with: ".")) }
        return nil
    }

    static func int(_ v: Any?) -> Int? { num(v).map { Int($0.rounded()) } }

    static func bool(_ v: Any?) -> Bool? {
        if let b = v as? Bool { return b }
        if let n = v as? NSNumber { return n.boolValue }
        if let s = (v as? String)?.trimmed.lowercased() {
            if ["true", "yes", "1", "open"].contains(s) { return true }
            if ["false", "no", "0", "closed"].contains(s) { return false }
        }
        return nil
    }

    static func strs(_ v: Any?) -> [String] {
        if let a = v as? [Any] { return a.map { str($0) }.filter { !$0.isEmpty } }
        if let s = v as? String, !s.trimmed.isEmpty { return [s.trimmed] }
        return []
    }

    static func dict(_ v: Any?) -> [String: Any] { (v as? [String: Any]) ?? [:] }
    static func dicts(_ v: Any?) -> [[String: Any]] { (v as? [Any])?.compactMap { $0 as? [String: Any] } ?? [] }

    /// The JSON object a text consists of, with nothing around it.
    static func whole(_ text: String) -> [String: Any]? {
        guard let d = text.data(using: .utf8) else { return nil }
        return (try? JSONSerialization.jsonObject(with: d)) as? [String: Any]
    }

    /// The JSON object in a model's answer: the whole text, a ```json fence, or the outermost balanced {...}.
    static func object(in text: String) -> [String: Any]? {
        let t = text.trimmed
        if let o = whole(t) { return o }
        if let fence = t.range(of: "```json") ?? t.range(of: "```") {
            let rest = t[fence.upperBound...]
            if let end = rest.range(of: "```"), let o = whole(String(rest[..<end.lowerBound])) { return o }
        }
        // Outermost balanced braces, ignoring braces inside strings.
        let chars = Array(t)
        var start: Int?
        var depth = 0
        var inString = false
        var escaped = false
        for (i, c) in chars.enumerated() {
            if inString {
                if escaped { escaped = false } else if c == "\\" { escaped = true } else if c == "\"" { inString = false }
                continue
            }
            if c == "\"" { inString = true; continue }
            if c == "{" {
                if depth == 0 { start = i }
                depth += 1
            } else if c == "}", depth > 0 {
                depth -= 1
                if depth == 0, let s = start, let o = whole(String(chars[s...i])) { return o }
            }
        }
        return nil
    }
}

/// JSON with the keys in a fixed order. Structured outputs keep the order of the schema's properties, so the
/// schemas are written with this instead of a dictionary (whose order changes from launch to launch).
indirect enum JNode {
    case obj([(String, JNode)])
    case arr([JNode])
    case str(String)
    case num(Double)
    case int(Int)
    case bool(Bool)

    var json: String {
        switch self {
        case let .obj(pairs):
            return "{" + pairs.map { JNode.quote($0.0) + ":" + $0.1.json }.joined(separator: ",") + "}"
        case let .arr(items):
            return "[" + items.map { $0.json }.joined(separator: ",") + "]"
        case let .str(s):
            return JNode.quote(s)
        case let .num(d):
            return d.rounded() == d && abs(d) < 1e15 ? String(Int(d)) : String(d)
        case let .int(i):
            return String(i)
        case let .bool(b):
            return b ? "true" : "false"
        }
    }

    static func quote(_ s: String) -> String {
        var out = "\""
        for u in s.unicodeScalars {
            switch u {
            case "\"": out += "\\\""
            case "\\": out += "\\\\"
            case "\n": out += "\\n"
            case "\r": out += "\\r"
            case "\t": out += "\\t"
            default:
                if u.value < 0x20 {
                    out += String(format: "\\u%04x", u.value)
                } else {
                    out.unicodeScalars.append(u)
                }
            }
        }
        return out + "\""
    }
}

/// A colour as red, green and blue from 0 to 1, read from and written as "#RRGGBB".
struct RGB: Equatable, Hashable {
    var r: Double
    var g: Double
    var b: Double

    init(r: Double, g: Double, b: Double) {
        self.r = min(max(r, 0), 1)
        self.g = min(max(g, 0), 1)
        self.b = min(max(b, 0), 1)
    }

    init?(hex: String) {
        var s = hex.trimmed.uppercased()
        if s.hasPrefix("#") { s.removeFirst() }
        if s.count == 3 { s = s.map { "\($0)\($0)" }.joined() }
        guard s.count == 6, let v = UInt32(s, radix: 16) else { return nil }
        self.init(r: Double((v >> 16) & 0xFF) / 255, g: Double((v >> 8) & 0xFF) / 255, b: Double(v & 0xFF) / 255)
    }

    var hex: String {
        String(format: "#%02X%02X%02X", Int((r * 255).rounded()), Int((g * 255).rounded()), Int((b * 255).rounded()))
    }

    func mix(_ o: RGB, _ t: Double) -> RGB {
        RGB(r: r + (o.r - r) * t, g: g + (o.g - g) * t, b: b + (o.b - b) * t)
    }

    /// Relative luminance (WCAG).
    var luminance: Double {
        func lin(_ c: Double) -> Double { c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)
    }

    func contrast(with o: RGB) -> Double {
        let a = luminance, b = o.luminance
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    /// CIE L*a*b* (D65), for telling colours apart the way an eye does.
    var lab: (l: Double, a: Double, b: Double) {
        func lin(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        let R = lin(r), G = lin(g), B = lin(b)
        let x = (R * 0.4124 + G * 0.3576 + B * 0.1805) / 0.95047
        let y = (R * 0.2126 + G * 0.7152 + B * 0.0722)
        let z = (R * 0.0193 + G * 0.1192 + B * 0.9505) / 1.08883
        func f(_ t: Double) -> Double { t > 0.008856 ? pow(t, 1.0 / 3.0) : 7.787 * t + 16.0 / 116.0 }
        let fx = f(x), fy = f(y), fz = f(z)
        return (116 * fy - 16, 500 * (fx - fy), 200 * (fy - fz))
    }

    func distance(to o: RGB) -> Double {
        let p = lab, q = o.lab
        return sqrt(pow(p.l - q.l, 2) + pow(p.a - q.a, 2) + pow(p.b - q.b, 2))
    }

    /// Hue, saturation and value, each 0 to 1.
    var hsv: (h: Double, s: Double, v: Double) {
        let mx = max(r, g, b), mn = min(r, g, b), d = mx - mn
        var h = 0.0
        if d > 0 {
            if mx == r { h = ((g - b) / d).truncatingRemainder(dividingBy: 6) }
            else if mx == g { h = (b - r) / d + 2 }
            else { h = (r - g) / d + 4 }
            h /= 6
            if h < 0 { h += 1 }
        }
        return (h, mx == 0 ? 0 : d / mx, mx)
    }
}

enum Clock {
    static func format(_ date: Date, _ pattern: String, zone: TimeZone = .current) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_IN")
        f.timeZone = zone
        f.dateFormat = pattern
        return f.string(from: date)
    }

    /// "Saturday 19 December 2026, 8:00 PM"
    static func long(_ date: Date, zone: TimeZone = .current) -> String { format(date, "EEEE d MMMM yyyy, h:mm a", zone: zone) }
    /// "8:00 PM"
    static func time(_ date: Date, zone: TimeZone = .current) -> String { format(date, "h:mm a", zone: zone) }
    /// "Sat 19 Dec"
    static func day(_ date: Date, zone: TimeZone = .current) -> String { format(date, "EEE d MMM", zone: zone) }

    /// "today", "yesterday", "3 days ago", "on 2 Dec"
    static func ago(_ date: Date, now: Date = Date()) -> String {
        let cal = Calendar.current
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: date), to: cal.startOfDay(for: now)).day ?? 0
        switch days {
        case ..<0: return "on " + format(date, "d MMM")
        case 0: return "today"
        case 1: return "yesterday"
        case 2...13: return "\(days) days ago"
        default: return "on " + format(date, "d MMM")
        }
    }
}
