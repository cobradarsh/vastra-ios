import PhotosUI
import SwiftUI
import UIKit

/// A piece's picture: the cut-out floating on a soft light, or the photo filling a rounded tile.
struct PiecePicture: View {
    @EnvironmentObject private var store: Store
    @Environment(\.theme) private var t
    let item: WardrobeItem
    var maxEdge = 500
    var radius: CGFloat = 16

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        ZStack {
            shape.fill(LinearGradient(colors: [t.text.opacity(0.10), t.text.opacity(0.04)], startPoint: .top, endPoint: .bottom))
            if item.hasCutout {
                StoredImage(path: store.display(item), maxEdge: maxEdge)
                    .padding(radius * 0.7)
                    .shadow(color: .black.opacity(0.35), radius: 8, y: 5)
            } else if store.images.exists(Store.photoFile(item.id)) {
                StoredImage(path: Store.photoFile(item.id), maxEdge: maxEdge, fill: true)
                    .clipShape(shape)
            } else {
                GlyphView(glyph: Glyph.of(item.category))
                    .foregroundColor(t.faint)
                    .padding(radius * 1.4)
            }
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(t.line, lineWidth: 1))
    }
}

/// A piece in the wardrobe grid.
struct ItemTile: View {
    @EnvironmentObject private var store: Store
    @Environment(\.theme) private var t
    let item: WardrobeItem

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            PiecePicture(item: item)
                .aspectRatio(0.84, contentMode: .fit)
                .overlay(alignment: .topLeading) {
                    Text(item.code)
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundColor(t.text)
                        .padding(.horizontal, 7).padding(.vertical, 3)
                        .background(Capsule().fill(t.bg.opacity(0.65)))
                        .padding(8)
                }
                .overlay(alignment: .topTrailing) {
                    Group {
                        if store.preparing.contains(item.id) || store.tagging.contains(item.id) {
                            ProgressView().scaleEffect(0.75).tint(t.accent)
                                .padding(6).background(Circle().fill(t.bg.opacity(0.65)))
                        } else if item.favorite {
                            Image(systemName: "heart.fill").font(.system(size: 11)).foregroundColor(t.accent)
                                .padding(7).background(Circle().fill(t.bg.opacity(0.65)))
                        }
                    }
                    .padding(6)
                }
            VStack(alignment: .leading, spacing: 4) {
                Text(item.tagged || !item.name.isEmpty ? item.displayName : (store.tagging.contains(item.id) ? "Reading…" : "New piece"))
                    .font(.system(size: 14, weight: .semibold)).foregroundColor(t.text).lineLimit(1)
                HStack(spacing: 5) {
                    ForEach(Array(item.colors.prefix(3).enumerated()), id: \.offset) { _, c in
                        ColorDot(color: c, size: 10, showName: false)
                    }
                    Text(item.kind.isEmpty ? item.category.short : item.kind)
                        .font(.system(size: 12)).foregroundColor(t.faint).lineLimit(1)
                }
            }
            .padding(.horizontal, 2)
        }
    }
}

/// A small picture of a piece by its code, with the code under it.
struct ItemThumb: View {
    @EnvironmentObject private var store: Store
    @Environment(\.theme) private var t
    let code: String
    var size: CGFloat = 56
    var label = true

    var body: some View {
        VStack(spacing: 4) {
            if let item = store.item(code: code) {
                PiecePicture(item: item, maxEdge: 300, radius: 12).frame(width: size, height: size * 1.1)
            } else {
                RoundedRectangle(cornerRadius: 12, style: .continuous).fill(t.text.opacity(0.06))
                    .frame(width: size, height: size * 1.1)
                    .overlay(Text("?").foregroundColor(t.faint))
            }
            if label {
                Text(code).font(.system(size: 11, weight: .bold, design: .rounded)).foregroundColor(t.sub)
            }
        }
    }
}

/// Text with wardrobe pieces written as [U3] shown by name, in the accent colour.
struct RefText: View {
    @EnvironmentObject private var store: Store
    @Environment(\.theme) private var t
    let text: String
    var font: Font = .system(size: 15)
    var color: Color?

    var body: some View {
        Catalog.segments(text).reduce(Text("")) { acc, seg in
            if let code = seg.code {
                let name = store.item(code: code)?.displayName.lowercased() ?? code
                return acc + Text(name).fontWeight(.semibold).foregroundColor(t.accent)
            }
            return acc + Text(seg.text)
        }
        .font(font)
        .foregroundColor(color ?? t.text)
        .lineSpacing(3)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The pieces a text mentions, as a row of small pictures that open the piece.
struct RefStrip: View {
    @EnvironmentObject private var router: Router
    let codes: [String]
    @EnvironmentObject private var store: Store

    var body: some View {
        if !codes.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(codes, id: \.self) { c in
                        Button {
                            if let i = store.item(code: c) { router.show(.item(i.id)) }
                        } label: { ItemThumb(code: c, size: 48) }
                        .buttonStyle(Pressable())
                    }
                }
            }
        }
    }
}

/// A look laid out flat, the way a stylist pins it to a board: top and bottom on the left, shoes and accessories
/// on the right.
struct LookBoard: View {
    @EnvironmentObject private var store: Store
    @Environment(\.theme) private var t
    let codes: [String]
    var height: CGFloat = 290

    var body: some View {
        let items = codes.compactMap { store.item(code: $0) }
        let upper = items.filter { $0.category == .upper }
        let lower = items.filter { $0.category == .lower }
        let feet = items.filter { $0.category == .footwear }
        let acc = Array(items.filter { $0.category == .accessory }.prefix(3))
        HStack(alignment: .center, spacing: 10) {
            VStack(spacing: 10) {
                ForEach(upper) { BoardPiece(item: $0) }
                ForEach(lower) { BoardPiece(item: $0) }
                if upper.isEmpty && lower.isEmpty { Spacer() }
            }
            .frame(maxWidth: .infinity)
            if !(feet.isEmpty && acc.isEmpty) {
                VStack(spacing: 10) {
                    ForEach(acc) { BoardPiece(item: $0) }
                    ForEach(feet) { BoardPiece(item: $0) }
                }
                .frame(width: 112)
            }
        }
        .padding(12)
        .frame(height: height)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(RadialGradient(colors: [t.text.opacity(0.13), t.text.opacity(0.04)], center: .center, startRadius: 10, endRadius: 260))
        )
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(t.line, lineWidth: 1))
    }
}

private struct BoardPiece: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var router: Router
    @Environment(\.theme) private var t
    let item: WardrobeItem

    var body: some View {
        Button { router.push(.item(item.id)) } label: {
            ZStack(alignment: .bottomLeading) {
                if item.hasCutout {
                    StoredImage(path: store.display(item), maxEdge: 500)
                        .shadow(color: .black.opacity(0.4), radius: 9, y: 6)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    StoredImage(path: Store.photoFile(item.id), maxEdge: 500, fill: true)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                Text(item.code)
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundColor(t.text)
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(Capsule().fill(t.bg.opacity(0.7)))
                    .padding(4)
            }
        }
        .buttonStyle(Pressable())
    }
}

/// One message in a follow-up conversation.
struct Bubble: View {
    @Environment(\.theme) private var t
    let turn: ChatTurn

    var body: some View {
        HStack {
            if turn.mine { Spacer(minLength: 48) }
            VStack(alignment: .leading, spacing: 8) {
                if turn.mine {
                    Text(turn.text).font(.system(size: 15)).foregroundColor(t.onAccent)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    RefText(text: turn.text)
                    RefStrip(codes: Catalog.refs(in: turn.text))
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(turn.mine ? AnyShapeStyle(t.accent) : AnyShapeStyle(t.card.opacity(0.9)))
            )
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(turn.mine ? Color.clear : t.line, lineWidth: 1))
            if !turn.mine { Spacer(minLength: 24) }
        }
    }
}

/// Where a follow-up question is typed.
struct ChatInput: View {
    @Environment(\.theme) private var t
    let placeholder: String
    var busy = false
    let send: (String) -> Void
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        HStack(alignment: .bottom, spacing: 10) {
            TextField(placeholder, text: $text, axis: .vertical)
                .lineLimit(1...5)
                .font(.system(size: 15))
                .foregroundColor(t.text)
                .focused($focused)
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(t.raised.opacity(0.6)))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(t.line, lineWidth: 1))
            Button {
                let s = text.trimmed
                guard !s.isEmpty else { return }
                text = ""
                focused = false
                Haptic.tap()
                send(s)
            } label: {
                Group {
                    if busy { ProgressView().tint(t.onAccent) } else { Image(systemName: "arrow.up").font(.system(size: 16, weight: .bold)) }
                }
                .foregroundColor(t.onAccent)
                .frame(width: 42, height: 42)
                .background(Circle().fill(t.accent.opacity(text.trimmed.isEmpty && !busy ? 0.4 : 1)))
            }
            .buttonStyle(Pressable())
            .disabled(busy || text.trimmed.isEmpty)
        }
    }
}

/// The conversation after an answer: the messages, the stylist writing, an error, and the input.
struct FollowUps<Extra: View>: View {
    @Environment(\.theme) private var t
    let turns: [ChatTurn]
    let progress: Progress?
    let error: String?
    let placeholder: String
    let retry: () -> Void
    let send: (String) -> Void
    @ViewBuilder var extra: (ChatTurn) -> Extra

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(text: "Ask a follow-up")
            ForEach(turns) { turn in
                Bubble(turn: turn)
                extra(turn)
            }
            if let p = progress {
                HStack(alignment: .top, spacing: 12) {
                    Dots().padding(.top, 6)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(p.written > 0 ? "Writing…" : "Thinking it over…").font(.system(size: 14, weight: .semibold)).foregroundColor(t.text)
                        LiveNotes(text: p.notes)
                    }
                }
                .glass(14)
            }
            if let e = error, progress == nil { ErrorCard(text: e, retry: retry) }
            ChatInput(placeholder: placeholder, busy: progress != nil, send: send)
        }
    }
}

/// What a request cost, small.
struct UsageLine: View {
    @Environment(\.theme) private var t
    let usage: Usage
    let model: String

    var body: some View {
        if usage.calls > 0 {
            Text("\(ClaudeModel.named(model).name) · \(usage.calls) request\(usage.calls == 1 ? "" : "s") · \(Int(usage.seconds)) s · \(Estimate.dollars(usage.cost))\(usage.searches > 0 ? " · \(usage.searches) web searches" : "")")
                .font(.system(size: 12))
                .foregroundColor(t.faint)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.top, 4)
        }
    }
}

/// The phone's camera, full screen.
struct CameraPicker: UIViewControllerRepresentable {
    var onPick: (UIImage) -> Void
    /// Called when the camera should close (after a photo, or on Cancel).
    var onDone: () -> Void

    static var available: Bool { UIImagePickerController.isSourceTypeAvailable(.camera) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let c = UIImagePickerController()
        c.sourceType = .camera
        c.cameraCaptureMode = .photo
        c.delegate = context.coordinator
        return c
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let img = info[.originalImage] as? UIImage { parent.onPick(img) }
            parent.onDone()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.onDone() }
    }
}

extension UIImage {
    /// The photo upright, its long edge at most `maxEdge`, as JPEG.
    func uprightJPEG(maxEdge: CGFloat = 3024, quality: CGFloat = 0.92) -> Data? {
        let long = max(size.width, size.height)
        let k = min(1, maxEdge / max(long, 1))
        let target = CGSize(width: floor(size.width * k), height: floor(size.height * k))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let img = UIGraphicsImageRenderer(size: target, format: format).image { _ in
            draw(in: CGRect(origin: .zero, size: target))
        }
        return img.jpegData(compressionQuality: quality)
    }
}

/// Loads the data of picked photos.
enum Picked {
    static func data(_ items: [PhotosPickerItem]) async -> [Data] {
        var out: [Data] = []
        for i in items {
            if let d = try? await i.loadTransferable(type: Data.self) { out.append(d) }
        }
        return out
    }
}

/// A line with an icon, a label and a value (for details).
struct InfoRow: View {
    @Environment(\.theme) private var t
    let icon: String
    let label: String
    let value: String

    var body: some View {
        if !value.trimmed.isEmpty {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Image(systemName: icon).font(.system(size: 13, weight: .semibold)).foregroundColor(t.accent).frame(width: 18)
                Text(label).font(.system(size: 14, weight: .semibold)).foregroundColor(t.sub).frame(width: 86, alignment: .leading)
                Text(value.capitalizedFirst).font(.system(size: 14)).foregroundColor(t.text)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
        }
    }
}

/// A bullet list in the theme's voice.
struct Bullets: View {
    @Environment(\.theme) private var t
    let items: [String]
    var icon = "circle.fill"
    var iconSize: CGFloat = 5

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, s in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Image(systemName: icon).font(.system(size: iconSize, weight: .bold)).foregroundColor(t.accent)
                        .frame(width: 12)
                    RefText(text: s)
                }
            }
        }
    }
}
