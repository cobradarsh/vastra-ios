import Foundation

/// Fashion names for colours, and the main colours of a picture.
enum ColorName {
    static let table: [(String, String)] = [
        ("Black", "#141414"), ("Charcoal", "#36454F"), ("Gunmetal", "#4A4D50"), ("Dark grey", "#555555"),
        ("Grey", "#808080"), ("Heather grey", "#9EA2A6"), ("Light grey", "#C8C8C8"), ("Silver", "#BFC1C2"),
        ("White", "#F7F7F5"), ("Off-white", "#F0EDE4"), ("Ivory", "#F3ECD8"), ("Cream", "#EFE2C2"),
        ("Ecru", "#E3D9BE"), ("Oatmeal", "#D7CAAE"), ("Beige", "#D3C09E"), ("Sand", "#C9B48A"),
        ("Stone", "#B5AB98"), ("Khaki", "#BBAE7A"), ("Taupe", "#8B7D6B"), ("Camel", "#C19A6B"),
        ("Tan", "#B5884F"), ("Caramel", "#A8692C"), ("Cognac", "#94481C"), ("Brown", "#6B4423"),
        ("Chocolate", "#4A2C1D"), ("Espresso", "#34251C"), ("Olive", "#6B6B2E"), ("Army green", "#4B5320"),
        ("Sage", "#9CAF88"), ("Mint", "#A8DCC0"), ("Kelly green", "#2E8B3E"), ("Emerald", "#1F7A4D"),
        ("Bottle green", "#0E4D3A"), ("Forest green", "#22472D"), ("Lime green", "#A3C43A"), ("Teal", "#1F6F70"),
        ("Turquoise", "#3BB5B0"), ("Navy", "#1C2541"), ("Midnight blue", "#15193A"), ("Indigo", "#3F3D7A"),
        ("Denim blue", "#3E5F8A"), ("Steel blue", "#4A6D8C"), ("Slate blue", "#5D6E8C"), ("Cobalt", "#1F4BB8"),
        ("Royal blue", "#2D50C8"), ("Sky blue", "#87BFE8"), ("Light blue", "#AECBE8"), ("Powder blue", "#C9DAEC"),
        ("Lavender", "#B9A7D6"), ("Lilac", "#C8A2C8"), ("Purple", "#6A3D9A"), ("Plum", "#5E2750"),
        ("Aubergine", "#3D1F33"), ("Burgundy", "#6D1A2E"), ("Wine", "#7A2E3A"), ("Maroon", "#5C1A1B"),
        ("Oxblood", "#4A0F12"), ("Red", "#C21E2C"), ("Brick red", "#A0412D"), ("Rust", "#B7471A"),
        ("Terracotta", "#C46A4A"), ("Burnt orange", "#CC5500"), ("Orange", "#E8731E"), ("Coral", "#F26B5B"),
        ("Salmon", "#F09A84"), ("Peach", "#F7C2A0"), ("Blush pink", "#E8B7B0"), ("Dusty rose", "#C98B8B"),
        ("Pink", "#EE8FB0"), ("Fuchsia", "#C2185B"), ("Mustard", "#D4A017"), ("Ochre", "#C28E2B"),
        ("Gold", "#C9A227"), ("Saffron", "#F4A62A"), ("Yellow", "#F2D13C"), ("Butter yellow", "#F4E6A6"),
        ("Copper", "#B06A3B"), ("Bronze", "#8C6A3E"), ("Rose gold", "#C99A8E"),
    ]

    private static let parsed: [(name: String, rgb: RGB)] = table.compactMap { n, h in RGB(hex: h).map { (n, $0) } }

    /// The nearest fashion name for a colour.
    static func name(_ c: RGB) -> String {
        parsed.min(by: { c.distance(to: $0.rgb) < c.distance(to: $1.rgb) })?.name ?? c.hex
    }

    /// The main colours of a picture's pixels (RGBA bytes), largest share first. Transparent pixels (a cut-out's
    /// background) are left out; for a plain photo the outer edge is left out, since the piece is usually in the middle.
    static func dominant(rgba: [UInt8], width: Int, height: Int, count: Int = 3) -> [NamedColor] {
        guard width > 0, height > 0, rgba.count >= width * height * 4 else { return [] }
        var hasAlpha = false
        for i in stride(from: 3, to: rgba.count, by: 4) where rgba[i] < 200 { hasAlpha = true; break }
        var samples: [RGB] = []
        samples.reserveCapacity(width * height)
        let mx = hasAlpha ? 0 : width / 8, my = hasAlpha ? 0 : height / 8
        for y in my..<(height - my) {
            for x in mx..<(width - mx) {
                let i = (y * width + x) * 4
                if rgba[i + 3] < 128 { continue }
                samples.append(RGB(r: Double(rgba[i]) / 255, g: Double(rgba[i + 1]) / 255, b: Double(rgba[i + 2]) / 255))
            }
        }
        return clusters(samples, k: max(count + 1, 4)).prefix(count).map {
            NamedColor(name: name($0.color), hex: $0.color.hex)
        }
    }

    /// k-means in Lab space; clusters under 8% of the pixels are dropped.
    static func clusters(_ samples: [RGB], k: Int) -> [(color: RGB, share: Double)] {
        guard !samples.isEmpty else { return [] }
        let points = samples.map { $0.lab }
        // Start from points far apart (deterministic: the first sample, then the farthest from those chosen).
        var centers = [points[0]]
        while centers.count < min(k, points.count) {
            var bestIndex = 0
            var bestGap = -1.0
            for (i, p) in points.enumerated() {
                let gap = centers.map { dist(p, $0) }.min() ?? 0
                if gap > bestGap { bestGap = gap; bestIndex = i }
            }
            if bestGap <= 0 { break }
            centers.append(points[bestIndex])
        }
        var assign = [Int](repeating: 0, count: points.count)
        for _ in 0..<10 {
            for (i, p) in points.enumerated() {
                var best = 0
                var bestD = Double.infinity
                for (c, center) in centers.enumerated() {
                    let d = dist(p, center)
                    if d < bestD { bestD = d; best = c }
                }
                assign[i] = best
            }
            var sums = [(Double, Double, Double, Int)](repeating: (0, 0, 0, 0), count: centers.count)
            for (i, p) in points.enumerated() {
                let a = assign[i]
                sums[a].0 += p.l; sums[a].1 += p.a; sums[a].2 += p.b; sums[a].3 += 1
            }
            for c in centers.indices where sums[c].3 > 0 {
                let n = Double(sums[c].3)
                centers[c] = (sums[c].0 / n, sums[c].1 / n, sums[c].2 / n)
            }
        }
        var counts = [Int](repeating: 0, count: centers.count)
        for a in assign { counts[a] += 1 }
        // Average the original colours of each cluster (more faithful than converting Lab back).
        var rgbSums = [(Double, Double, Double)](repeating: (0, 0, 0), count: centers.count)
        for (i, s) in samples.enumerated() {
            rgbSums[assign[i]].0 += s.r; rgbSums[assign[i]].1 += s.g; rgbSums[assign[i]].2 += s.b
        }
        let total = Double(points.count)
        var out: [(color: RGB, share: Double)] = []
        for c in centers.indices where counts[c] > 0 {
            let n = Double(counts[c])
            let share = n / total
            if share < 0.08 { continue }
            out.append((RGB(r: rgbSums[c].0 / n, g: rgbSums[c].1 / n, b: rgbSums[c].2 / n), share))
        }
        // Merge clusters that end up with the same name and nearly the same colour.
        var merged: [(color: RGB, share: Double)] = []
        for o in out.sorted(by: { $0.share > $1.share }) {
            if let j = merged.firstIndex(where: { $0.color.distance(to: o.color) < 12 }) {
                merged[j].share += o.share
            } else {
                merged.append(o)
            }
        }
        return merged.sorted { $0.share > $1.share }
    }

    private static func dist(_ p: (l: Double, a: Double, b: Double), _ q: (l: Double, a: Double, b: Double)) -> Double {
        let dl = p.l - q.l, da = p.a - q.a, db = p.b - q.b
        return dl * dl + da * da + db * db
    }
}
