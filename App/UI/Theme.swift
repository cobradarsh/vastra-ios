import SwiftUI
import UIKit

extension Color {
    init(hex: String) {
        let c = RGB(hex: hex) ?? RGB(r: 0.5, g: 0.5, b: 0.5)
        self.init(.sRGB, red: c.r, green: c.g, blue: c.b, opacity: 1)
    }

    init(_ rgb: RGB) {
        self.init(.sRGB, red: rgb.r, green: rgb.g, blue: rgb.b, opacity: 1)
    }
}

/// The colours of the screens, from the chosen palette.
struct Theme: Equatable {
    let palette: Palette
    let bg: Color
    /// Cards: the palette's surface colour blended into the background (keeps text easy to read).
    let card: Color
    let raised: Color
    let surface: Color
    let soft: Color
    let text: Color
    let sub: Color
    let faint: Color
    let accent: Color
    let accent2: Color
    let onAccent: Color
    let line: Color
    let glowA: Color
    let glowB: Color
    let uiBG: UIColor
    let uiText: UIColor
    let uiAccent: UIColor

    init(_ p: Palette) {
        palette = p
        let b = RGB(hex: p.bg)!, s = RGB(hex: p.surface)!, t = RGB(hex: p.text)!, r = RGB(hex: p.raised)!
        bg = Color(b)
        card = Color(b.mix(s, 0.62))
        raised = Color(b.mix(r, 0.55))
        surface = Color(s)
        soft = Color(hex: p.soft)
        text = Color(t)
        sub = Color(t.mix(b, 0.34))
        faint = Color(t.mix(b, 0.55))
        accent = Color(hex: p.accent)
        accent2 = Color(hex: p.accent2)
        onAccent = Color(hex: p.onAccent)
        line = Color(t).opacity(0.11)
        glowA = Color(hex: p.glowA)
        glowB = Color(hex: p.glowB)
        uiBG = UIColor(red: b.r, green: b.g, blue: b.b, alpha: 1)
        uiText = UIColor(red: t.r, green: t.g, blue: t.b, alpha: 1)
        let a = RGB(hex: p.accent)!
        uiAccent = UIColor(red: a.r, green: a.g, blue: a.b, alpha: 1)
    }

    static func == (l: Theme, r: Theme) -> Bool { l.palette.id == r.palette.id }
}

private struct ThemeKey: EnvironmentKey {
    static let defaultValue = Theme(Palette.named(Palette.defaultID))
}

extension EnvironmentValues {
    var theme: Theme {
        get { self[ThemeKey.self] }
        set { self[ThemeKey.self] = newValue }
    }
}

enum Fonts {
    /// Headings in New York, the system serif: an editorial voice.
    static func display(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> Font { .system(size: size, weight: weight, design: .serif) }
    static func body(_ size: CGFloat = 15, _ weight: Font.Weight = .regular) -> Font { .system(size: size, weight: weight) }
}

/// The background of every screen: the palette's darkest colour with two soft lights, like the palette pictures.
struct Backdrop: View {
    @Environment(\.theme) private var t

    var body: some View {
        GeometryReader { g in
            ZStack {
                t.bg
                RadialGradient(colors: [t.glowA.opacity(0.26), t.glowA.opacity(0.0)], center: UnitPoint(x: 0.08, y: 0.02),
                               startRadius: 0, endRadius: max(g.size.width, 380) * 1.05)
                RadialGradient(colors: [t.glowB.opacity(0.24), t.glowB.opacity(0.0)], center: UnitPoint(x: 0.98, y: 0.9),
                               startRadius: 0, endRadius: max(g.size.width, 380) * 1.15)
            }
        }
        .ignoresSafeArea()
    }
}

/// Corner sizes. The iPhone 18 build follows the rounder shapes of iOS 26 and later.
enum Corner {
    #if IOS27
    static let card: CGFloat = 26
    #else
    static let card: CGFloat = 22
    #endif
}

extension View {
    /// A card in the palette's colour, with a hairline edge.
    func glass(_ padding: CGFloat = 16, radius: CGFloat = Corner.card, tint: Color? = nil) -> some View {
        modifier(GlassCard(padding: padding, radius: radius, tint: tint))
    }

    /// A control or message that floats over the page: Liquid Glass on the iPhone 18, frosted before that.
    func floating<S: InsettableShape>(_ shape: S, tint: Color? = nil) -> some View {
        modifier(FloatingSurface(shape: shape, tint: tint))
    }

    /// Where a screen grows from when this opens it (see ZoomedScreen).
    func zoomSource(_ id: UUID, radius: CGFloat) -> some View { modifier(ZoomSource(id: id, radius: radius)) }

    /// The screen's background and, before iOS 26, solid bars in the palette's colour.
    func screen() -> some View { modifier(ScreenStyle()) }

    func hideKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}

struct GlassCard: ViewModifier {
    @Environment(\.theme) private var t
    var padding: CGFloat
    var radius: CGFloat
    var tint: Color?

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(CardSurface(radius: radius, tint: tint))
    }
}

/// What a card is made of. On iOS 16 to 26: the card colour over frosted glass. On the iPhone 18: the card colour,
/// lit from above. iOS 26 and later keep glass for the controls that float over a page, and a long page of blurs
/// is what costs a phone its frames and battery.
struct CardSurface: ViewModifier {
    @Environment(\.theme) private var t
    var radius: CGFloat = Corner.card
    var tint: Color?

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        #if IOS27
        content
            .background {
                ZStack {
                    shape.fill(t.card.opacity(tint == nil ? 0.92 : 0.7))
                    if let c = tint { shape.fill(c) }
                }
            }
            .overlay(shape.strokeBorder(LinearGradient(colors: [t.text.opacity(0.2), t.text.opacity(0.06)], startPoint: .top, endPoint: .bottom),
                                        lineWidth: 1))
        #else
        content
            .background(shape.fill((tint ?? t.card).opacity(0.86)))
            .background(.ultraThinMaterial, in: shape)
            .overlay(shape.strokeBorder(t.line, lineWidth: 1))
        #endif
    }
}

struct FloatingSurface<S: InsettableShape>: ViewModifier {
    @Environment(\.theme) private var t
    let shape: S
    var tint: Color?

    func body(content: Content) -> some View {
        #if IOS27
        if let c = tint {
            content.glassEffect(.regular.tint(c).interactive(), in: shape)
        } else {
            content.glassEffect(.regular.interactive(), in: shape)
        }
        #else
        content
            .background(shape.fill(tint ?? t.raised.opacity(0.92)))
            .background(.ultraThinMaterial, in: shape)
            .overlay(shape.strokeBorder(t.line, lineWidth: tint == nil ? 1 : 0))
        #endif
    }
}

private struct ZoomSpaceKey: EnvironmentKey {
    static let defaultValue: Namespace.ID? = nil
}

extension EnvironmentValues {
    /// Shared by the tiles and the screens they open.
    var zoomSpace: Namespace.ID? {
        get { self[ZoomSpaceKey.self] }
        set { self[ZoomSpaceKey.self] = newValue }
    }
}

struct ZoomSource: ViewModifier {
    @Environment(\.zoomSpace) private var space
    let id: UUID
    let radius: CGFloat

    func body(content: Content) -> some View {
        #if IOS27
        if let s = space {
            content.matchedTransitionSource(id: id, in: s) { source in
                source.clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            }
        } else {
            content
        }
        #else
        content
        #endif
    }
}

/// On the iPhone 18 a piece or a check grows out of the picture that was tapped, and shrinks back into it.
struct ZoomedScreen: ViewModifier {
    @Environment(\.zoomSpace) private var space
    /// Nil when it was opened from somewhere else (it then slides in).
    let id: UUID?

    func body(content: Content) -> some View {
        #if IOS27
        if let s = space, let i = id {
            content.navigationTransition(.zoom(sourceID: i, in: s))
        } else {
            content
        }
        #else
        content
        #endif
    }
}

struct ScreenStyle: ViewModifier {
    @Environment(\.theme) private var t

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content
                .background(Backdrop())
                .scrollContentBackground(.hidden)
        } else {
            content
                .background(Backdrop())
                .scrollContentBackground(.hidden)
                .toolbarBackground(t.bg.opacity(0.94), for: .navigationBar)
                .toolbarBackground(.visible, for: .navigationBar)
                .toolbarBackground(t.bg, for: .tabBar)
                .toolbarBackground(.visible, for: .tabBar)
        }
    }
}

/// A small spaced-out capital label over a section.
struct Kicker: View {
    @Environment(\.theme) private var t
    let text: String
    var color: Color?

    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 11, weight: .bold))
            .tracking(1.6)
            .foregroundColor(color ?? t.accent)
    }
}

/// The top of a main screen: a kicker over a large serif title.
struct ScreenHeader<Trailing: View>: View {
    @Environment(\.theme) private var t
    let kicker: String
    let title: String
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 4) {
                Kicker(text: kicker)
                Text(title).font(Fonts.display(34)).foregroundColor(t.text)
            }
            Spacer(minLength: 8)
            trailing()
        }
        .padding(.top, 8)
    }
}

extension ScreenHeader where Trailing == EmptyView {
    init(kicker: String, title: String) {
        self.init(kicker: kicker, title: title) { EmptyView() }
    }
}

struct SectionTitle: View {
    @Environment(\.theme) private var t
    let text: String
    var note: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(text).font(Fonts.display(22)).foregroundColor(t.text)
            Spacer()
            if let n = note { Text(n).font(.footnote).foregroundColor(t.faint) }
        }
        .padding(.top, 10)
    }
}

/// The main call to action, in the accent colour.
struct PrimaryButton: View {
    @Environment(\.theme) private var t
    @Environment(\.isEnabled) private var enabled
    let title: String
    var icon: String?
    var busy = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                if busy { ProgressView().tint(t.onAccent) } else if let icon = icon { Image(systemName: icon).font(.system(size: 16, weight: .semibold)) }
                Text(title).lineLimit(1).minimumScaleFactor(0.8)
            }
            .font(.system(size: 17, weight: .semibold))
            .foregroundColor(t.onAccent)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .background(Capsule().fill(t.accent))
            .shadow(color: t.accent.opacity(enabled ? 0.35 : 0), radius: 14, y: 6)
            .opacity(enabled ? (busy ? 0.75 : 1) : 0.4)
        }
        .buttonStyle(Pressable())
        .disabled(busy)
    }
}

struct SecondaryButton: View {
    @Environment(\.theme) private var t
    let title: String
    var icon: String?
    var color: Color?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                if let icon = icon { Image(systemName: icon).font(.system(size: 14, weight: .semibold)) }
                Text(title).lineLimit(1).minimumScaleFactor(0.8)
            }
            .font(.system(size: 15, weight: .semibold))
            .foregroundColor(color ?? t.text)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 13)
            .background(Capsule().fill(t.raised.opacity(0.7)))
            .overlay(Capsule().strokeBorder(t.line, lineWidth: 1))
        }
        .buttonStyle(Pressable())
    }
}

/// A round button with an icon.
struct RoundButton: View {
    @Environment(\.theme) private var t
    let icon: String
    var filled = false
    var size: CGFloat = 40
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: size * 0.4, weight: .semibold))
                .foregroundColor(filled ? t.onAccent : t.text)
                .frame(width: size, height: size)
                .floating(Circle(), tint: filled ? t.accent : nil)
        }
        .buttonStyle(Pressable())
    }
}

struct Pressable: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.88 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

/// A small rounded label.
struct Tag: View {
    @Environment(\.theme) private var t
    let text: String
    var icon: String?
    var color: Color?
    var filled = false

    var body: some View {
        HStack(spacing: 4) {
            if let icon = icon { Image(systemName: icon).font(.system(size: 10, weight: .bold)) }
            Text(text).font(.system(size: 12, weight: .semibold)).lineLimit(1)
        }
        .foregroundColor(filled ? t.onAccent : (color ?? t.sub))
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(Capsule().fill(filled ? (color ?? t.accent) : (color ?? t.text).opacity(0.10)))
    }
}

/// A chip that can be picked.
struct ChoiceChip: View {
    @Environment(\.theme) private var t
    let text: String
    var icon: String?
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: { Haptic.tap(); action() }) {
            HStack(spacing: 6) {
                if let icon = icon { Image(systemName: icon).font(.system(size: 12, weight: .semibold)) }
                Text(text).font(.system(size: 14, weight: .semibold)).lineLimit(1)
            }
            .foregroundColor(selected ? t.onAccent : t.text)
            .padding(.horizontal, 13)
            .padding(.vertical, 9)
            .background(Capsule().fill(selected ? t.accent : t.raised.opacity(0.6)))
            .overlay(Capsule().strokeBorder(selected ? Color.clear : t.line, lineWidth: 1))
        }
        .buttonStyle(Pressable())
    }
}

/// Wraps chips onto as many rows as they need.
struct Flow: Layout {
    var spacing: CGFloat = 8

    private func rows(_ width: CGFloat, _ subviews: Subviews) -> (frames: [CGRect], size: CGSize) {
        var frames: [CGRect] = []
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, widest: CGFloat = 0
        for s in subviews {
            let size = s.sizeThatFits(ProposedViewSize(width: width, height: nil))
            if x > 0, x + size.width > width {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            frames.append(CGRect(origin: CGPoint(x: x, y: y), size: size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            widest = max(widest, x - spacing)
        }
        return (frames, CGSize(width: widest, height: y + rowHeight))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 10_000
        let r = rows(width, subviews)
        return CGSize(width: proposal.width ?? r.size.width, height: r.size.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let r = rows(bounds.width, subviews)
        for (i, s) in subviews.enumerated() {
            let f = r.frames[i]
            s.place(at: CGPoint(x: bounds.minX + f.minX, y: bounds.minY + f.minY), anchor: .topLeading,
                    proposal: ProposedViewSize(width: f.width, height: f.height))
        }
    }
}

/// A colour as a dot with its name.
struct ColorDot: View {
    @Environment(\.theme) private var t
    let color: NamedColor
    var size: CGFloat = 16
    var showName = true

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(color.hex.isEmpty ? t.faint : Color(hex: color.hex))
                .frame(width: size, height: size)
                .overlay(Circle().strokeBorder(Color.white.opacity(0.22), lineWidth: 1))
            if showName { Text(color.name).font(.system(size: 13, weight: .medium)).foregroundColor(t.sub).lineLimit(1) }
        }
    }
}

/// Colours as a row of swatches, each with its name underneath.
struct SwatchRow: View {
    @Environment(\.theme) private var t
    let colors: [NamedColor]
    var size: CGFloat = 44

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 12) {
                ForEach(Array(colors.enumerated()), id: \.offset) { _, c in
                    VStack(spacing: 6) {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(c.hex.isEmpty ? t.faint : Color(hex: c.hex))
                            .frame(width: size, height: size)
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.white.opacity(0.18), lineWidth: 1))
                            .shadow(color: .black.opacity(0.25), radius: 6, y: 3)
                        Text(c.name).font(.system(size: 11, weight: .medium)).foregroundColor(t.sub)
                            .lineLimit(2).multilineTextAlignment(.center).frame(width: size + 18)
                    }
                }
            }
            .padding(.vertical, 2)
        }
    }
}

/// The score of a mirror check, as a ring.
struct ScoreRing: View {
    @Environment(\.theme) private var t
    let score: Double
    var size: CGFloat = 64

    var body: some View {
        ZStack {
            Circle().stroke(t.text.opacity(0.12), lineWidth: size * 0.09)
            Circle()
                .trim(from: 0, to: CGFloat(min(max(score / 10, 0), 1)))
                .stroke(AngularGradient(colors: [t.accent2, t.accent, t.accent], center: .center),
                        style: StrokeStyle(lineWidth: size * 0.09, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: -2) {
                Text(score > 0 ? String(format: score.truncatingRemainder(dividingBy: 1) == 0 ? "%.0f" : "%.1f", score) : "–")
                    .font(Fonts.display(size * 0.34, .bold))
                    .foregroundColor(t.text)
                Text("/ 10").font(.system(size: size * 0.14, weight: .semibold)).foregroundColor(t.faint)
            }
        }
        .frame(width: size, height: size)
    }
}

/// Dots for a 1-to-n measure (formality, warmth).
struct Meter: View {
    @Environment(\.theme) private var t
    let value: Int
    let of: Int

    var body: some View {
        HStack(spacing: 4) {
            ForEach(1...of, id: \.self) { i in
                Capsule().fill(i <= value ? t.accent : t.text.opacity(0.14)).frame(width: 14, height: 5)
            }
        }
    }
}

/// A picture the app keeps, loaded off the main thread.
/// Loads the picture for one StoredImage. It is started from the view's body, not from `.task` or `.onAppear`:
/// iOS 16 does not tell a view that it appeared when it goes on screen in the same moment as a switch of tabs
/// (new demo pieces, the look sent to the mirror), and the picture then never came.
final class StoredImageLoader: ObservableObject {
    @Published private(set) var image: UIImage?
    private var imagePath = ""
    private var key = ""

    func load(_ images: ImageStore, _ path: String, maxEdge: Int, version: Int) {
        let k = "\(path)#\(maxEdge)#\(version)"
        guard k != key else { return }
        key = k
        Task { @MainActor in
            let img = await images.image(path, maxEdge: maxEdge)
            guard self.key == k else { return }
            self.imagePath = path
            self.image = img
        }
    }

    /// The loaded picture, if it is this path's (a view that is given another path keeps nothing stale).
    func current(_ path: String) -> UIImage? { imagePath == path ? image : nil }
}

struct StoredImage: View {
    @EnvironmentObject private var store: Store
    @Environment(\.theme) private var t
    let path: String
    var maxEdge = 600
    var fill = false

    @StateObject private var loader = StoredImageLoader()
    @State private var version = 0

    var body: some View {
        let _ = loader.load(store.images, path, maxEdge: maxEdge, version: version)
        ZStack {
            if let img = loader.current(path) ?? store.images.cached(path, maxEdge: maxEdge) {
                Image(uiImage: img)
                    .resizable()
                    .aspectRatio(contentMode: fill ? .fill : .fit)
            } else {
                Rectangle().fill(t.text.opacity(0.05))
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .vsImageChanged)) { note in
            // Saved (or replaced) after this view appeared: load it again.
            if (note.object as? String) == path { version += 1 }
        }
    }
}

/// A message that something went wrong, with a way to try again.
struct ErrorCard: View {
    @Environment(\.theme) private var t
    let text: String
    var retry: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundColor(t.accent)
                Text(text).font(.system(size: 14)).foregroundColor(t.text).fixedSize(horizontal: false, vertical: true)
            }
            if let r = retry {
                SecondaryButton(title: "Try again", icon: "arrow.clockwise", action: r)
            }
        }
        .glass(14, tint: t.accent.opacity(0.18))
    }
}

/// A friendly empty screen.
struct EmptyState: View {
    @Environment(\.theme) private var t
    let icon: AnyView
    let title: String
    let text: String

    var body: some View {
        VStack(spacing: 12) {
            icon
                .frame(width: 54, height: 54)
                .foregroundColor(t.accent)
                .padding(18)
                .background(Circle().fill(t.accent.opacity(0.12)))
            Text(title).font(Fonts.display(21)).foregroundColor(t.text)
            Text(text).font(.system(size: 15)).foregroundColor(t.sub).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 26)
        .padding(.horizontal, 12)
    }
}

struct ToastView: View {
    @Environment(\.theme) private var t
    let toast: Toast

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: toast.icon).foregroundColor(t.accent)
            Text(toast.text).font(.system(size: 15, weight: .semibold)).foregroundColor(t.text)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .floating(Capsule())
        .shadow(color: .black.opacity(0.45), radius: 14, y: 5)
    }
}

/// What the stylist is doing as it works: the newest title, which fades into the next one, or the end of its notes.
struct LiveNotes: View {
    @Environment(\.theme) private var t
    let progress: Progress

    /// The title, or the last sentence or two of the notes, tidied (the summaries come in pieces).
    private var shown: String {
        if !progress.title.isEmpty { return progress.title }
        let flat = progress.notes.replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "  ", with: " ").trimmed
        guard flat.count > 220 else { return flat }
        let tail = String(flat.suffix(220))
        if let dot = tail.firstIndex(where: { $0 == "." || $0 == "!" || $0 == "?" }), tail.distance(from: tail.startIndex, to: dot) < 110 {
            return String(tail[tail.index(after: dot)...]).trimmed
        }
        return "…" + tail
    }

    var body: some View {
        if !shown.isEmpty {
            Text(shown)
                .font(.system(size: 14).italic())
                .foregroundColor(t.sub)
                .lineLimit(4)
                .fixedSize(horizontal: false, vertical: true)
                .contentTransition(progress.title.isEmpty ? .identity : .opacity)
                .animation(.easeInOut(duration: 0.25), value: shown)
        }
    }
}

/// Typing dots in the accent colour.
struct Dots: View {
    @Environment(\.theme) private var t

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60)) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            HStack(spacing: 5) {
                ForEach(0..<3, id: \.self) { i in
                    Circle().fill(t.accent).frame(width: 7, height: 7)
                        .opacity(0.35 + 0.65 * abs(sin(time * 2.6 - Double(i) * 0.6)))
                }
            }
        }
    }
}

/// A slow shimmer across a picture while it is being read.
struct Scan: View {
    @Environment(\.theme) private var t

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60)) { context in
            GeometryReader { g in
                let phase = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 2.6) / 2.6
                LinearGradient(colors: [t.accent.opacity(0), t.accent.opacity(0.35), t.accent.opacity(0)], startPoint: .top, endPoint: .bottom)
                    .frame(height: g.size.height * 0.22)
                    .offset(y: CGFloat(phase) * g.size.height * 1.22 - g.size.height * 0.22)
            }
        }
        .allowsHitTesting(false)
    }
}
