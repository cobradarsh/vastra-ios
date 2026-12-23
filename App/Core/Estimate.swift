import Foundation

/// Rough costs, shown before a request is made. Pictures cost about (width / 28) x (height / 28) tokens.
enum Estimate {
    static func imageTokens(_ w: Int, _ h: Int) -> Int {
        Int((Double(w) / 28).rounded(.up) * (Double(h) / 28).rounded(.up))
    }

    /// An occasion: venue research with web search, then the styling request with every piece's picture.
    static func ask(items: Int, model: String) -> Double {
        let m = ClaudeModel.named(model)
        let research = 14_000.0 * m.input + 2_500 * m.output
        let pieces = Double(items) * (Double(imageTokens(448, 448)) * 0.8 + 45)
        let photos = 6.0 * Double(imageTokens(1024, 683)) + Double(imageTokens(1024, 1400))
        let styling = (3_500 + pieces + photos) * m.input + 8_000 * m.output
        return (research + styling) / 1_000_000 + 4 * 0.01
    }

    /// A mirror check: the photo, the face, every piece's picture, and the report.
    static func mirror(items: Int, model: String) -> Double {
        let m = ClaudeModel.named(model)
        let pieces = Double(min(items, 160)) * (Double(imageTokens(448, 448)) * 0.8 + 45)
        let input = 4_000 + Double(imageTokens(1536, 2048)) + Double(imageTokens(768, 768)) + pieces
        return (input * m.input + 6_000 * m.output) / 1_000_000
    }

    /// Cataloguing pieces, six to a request.
    static func tagging(items: Int, model: String) -> Double {
        let m = ClaudeModel.named(model)
        let input = 2_000 * ceil(Double(items) / 6) + Double(items) * Double(imageTokens(768, 768))
        return (input * m.input + Double(items) * 260 * m.output) / 1_000_000
    }

    /// How far along something that takes about `expected` seconds is after `seconds`. A guess (nobody knows how long
    /// the stylist will think): it always moves on and never says finished.
    static func progress(after seconds: Double, expected: Double) -> Double {
        0.97 * (1 - exp(-1.9 * max(0, seconds) / max(1, expected)))
    }

    static func dollars(_ v: Double) -> String {
        if v < 0.01 { return "under $0.01" }
        return String(format: "$%.2f", v)
    }
}
