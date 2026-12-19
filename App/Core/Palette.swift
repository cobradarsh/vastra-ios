import Foundation

/// The app's colour themes: the owner's eight six-colour palettes (by @pengsonal, the same ones behind the Miso
/// icon themes, hence the same names). Each keeps its six colours as given and says which one plays which part.
struct Palette: Identifiable, Equatable {
    let id: String
    let name: String
    let mood: String
    /// The six colours, darkest first, as in the owner's pictures.
    let swatches: [String]
    let bg: String
    let surface: String
    let raised: String
    let soft: String
    let text: String
    let accent: String
    let accent2: String
    /// The two lights behind the screens (left and right), like the glows in the palette pictures.
    let glowA: String
    let glowB: String

    static let all: [Palette] = [
        Palette(id: "dusk", name: "Dusk", mood: "Indigo & amber",
                swatches: ["#1A1A1F", "#2D2B55", "#6A5ACD", "#A678B9", "#F0D9B5", "#F4A62A"],
                bg: "#1A1A1F", surface: "#2D2B55", raised: "#6A5ACD", soft: "#A678B9", text: "#F0D9B5",
                accent: "#F4A62A", accent2: "#6A5ACD", glowA: "#F4A62A", glowB: "#6A5ACD"),
        Palette(id: "slate", name: "Slate", mood: "Graphite & neon rose",
                swatches: ["#121212", "#1F2937", "#334155", "#64748B", "#F1F5F9", "#EC4899"],
                bg: "#121212", surface: "#1F2937", raised: "#334155", soft: "#64748B", text: "#F1F5F9",
                accent: "#EC4899", accent2: "#64748B", glowA: "#EC4899", glowB: "#64748B"),
        Palette(id: "harbor", name: "Harbor", mood: "Navy & ember",
                swatches: ["#0B132B", "#1C2541", "#3A506B", "#5BC0DE", "#F4D6B0", "#D97706"],
                bg: "#0B132B", surface: "#1C2541", raised: "#3A506B", soft: "#5BC0DE", text: "#F4D6B0",
                accent: "#D97706", accent2: "#5BC0DE", glowA: "#D97706", glowB: "#5BC0DE"),
        Palette(id: "moss", name: "Moss", mood: "Forest & bone",
                swatches: ["#0F1F17", "#1E3A2E", "#3E5A3F", "#6B7F67", "#C7CBB8", "#3D4337"],
                bg: "#0F1F17", surface: "#1E3A2E", raised: "#3E5A3F", soft: "#6B7F67", text: "#C7CBB8",
                accent: "#C7CBB8", accent2: "#6B7F67", glowA: "#6B7F67", glowB: "#3E5A3F"),
        Palette(id: "velvet", name: "Velvet", mood: "Plum & coral",
                swatches: ["#1A0F2E", "#3B1B4F", "#7A2E6F", "#D6598F", "#F4D7D4", "#FF6B6B"],
                bg: "#1A0F2E", surface: "#3B1B4F", raised: "#7A2E6F", soft: "#D6598F", text: "#F4D7D4",
                accent: "#FF6B6B", accent2: "#D6598F", glowA: "#FF6B6B", glowB: "#D6598F"),
        Palette(id: "mocha", name: "Mocha", mood: "Espresso & latte",
                swatches: ["#1A120E", "#3A2418", "#6B4A2E", "#A88462", "#D5C4AE", "#4A4A46"],
                bg: "#1A120E", surface: "#3A2418", raised: "#6B4A2E", soft: "#A88462", text: "#D5C4AE",
                accent: "#A88462", accent2: "#6B4A2E", glowA: "#A88462", glowB: "#6B4A2E"),
        Palette(id: "lagoon", name: "Lagoon", mood: "Teal & rust",
                swatches: ["#0A0F14", "#0F3D3E", "#2E6F73", "#7FB3B8", "#EADCC8", "#C6601F"],
                bg: "#0A0F14", surface: "#0F3D3E", raised: "#2E6F73", soft: "#7FB3B8", text: "#EADCC8",
                accent: "#C6601F", accent2: "#7FB3B8", glowA: "#C6601F", glowB: "#2E6F73"),
        Palette(id: "jade", name: "Jade", mood: "Jade & bronze",
                swatches: ["#0B0F0D", "#1F2A1F", "#3E5A3F", "#8CA98C", "#D9C7A3", "#B08D57"],
                bg: "#0B0F0D", surface: "#1F2A1F", raised: "#3E5A3F", soft: "#8CA98C", text: "#D9C7A3",
                accent: "#B08D57", accent2: "#8CA98C", glowA: "#B08D57", glowB: "#8CA98C"),
    ]

    static let defaultID = "dusk"

    static func named(_ id: String) -> Palette { all.first { $0.id == id } ?? all[0] }

    /// Text and icons on the accent colour: the background colour, unless that would be hard to read.
    var onAccent: String {
        guard let a = RGB(hex: accent), let d = RGB(hex: bg), let t = RGB(hex: text) else { return bg }
        return a.contrast(with: d) >= a.contrast(with: t) ? bg : text
    }

    /// The lowest contrast among the pairs the screens rely on (text on the background and on cards, the accent
    /// button's label): a check for the tests.
    var worstContrast: Double {
        guard let b = RGB(hex: bg), let s = RGB(hex: surface), let t = RGB(hex: text), let a = RGB(hex: accent),
              let on = RGB(hex: onAccent) else { return 0 }
        let card = b.mix(s, 0.62)
        return min(t.contrast(with: b), t.contrast(with: card), a.contrast(with: on))
    }
}
