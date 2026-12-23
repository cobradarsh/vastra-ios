import PhotosUI
import SwiftUI

struct WardrobeView: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var router: Router
    @Environment(\.theme) private var t

    private let columns = [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)]

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ScreenHeader(kicker: "\(store.data.items.count) piece\(store.data.items.count == 1 ? "" : "s")", title: "Wardrobe") {
                        RoundButton(icon: "plus", filled: true, size: 46) { router.showAdd = true }
                    }
                    .id("top")
                    picker
                    status
                    let items = store.items(in: router.category)
                    if items.isEmpty {
                        VStack(spacing: 4) {
                            EmptyState(icon: AnyView(GlyphView(glyph: Glyph.of(router.category), line: 1.3)),
                                       title: "No \(router.category.title.lowercased()) yet",
                                       text: hint(router.category))
                            PrimaryButton(title: "Add \(router.category.title.lowercased())", icon: "plus") { router.showAdd = true }
                        }
                        .glass(18)
                    } else {
                        LazyVGrid(columns: columns, spacing: 20) {
                            ForEach(items) { i in
                                Button { router.wardrobePath.append(.item(i.id, zoom: true)) } label: { ItemTile(item: i) }
                                    .buttonStyle(Pressable())
                                    .id(i.code)
                            }
                        }
                    }
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 32)
            }
            .onChange(of: router.scrollTarget) { target in
                guard let target = target else { return }
                withAnimation { proxy.scrollTo(target, anchor: .top) }
            }
        }
        .screen()
        .toolbar(.hidden, for: .navigationBar)
    }

    private func hint(_ c: Category) -> String {
        switch c {
        case .upper: return "Shirts, tees, polos, kurtas, jackets, blazers: one piece per photo."
        case .lower: return "Trousers, jeans, chinos, shorts, skirts."
        case .footwear: return "Every pair you wear out: sneakers, loafers, boots, sandals, juttis."
        case .accessory: return "Watches, belts, sunglasses, bags, scarves, jewellery."
        }
    }

    private var picker: some View {
        HStack(spacing: 8) {
            ForEach(Category.allCases) { c in
                let selected = router.category == c
                Button {
                    Haptic.tap()
                    withAnimation(.easeOut(duration: 0.2)) { router.category = c }
                } label: {
                    VStack(spacing: 5) {
                        GlyphView(glyph: Glyph.of(c), line: 1.6).frame(width: 24, height: 24)
                        Text(c.short).font(.system(size: 12, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                        Text("\(store.data.items.filter { $0.category == c }.count)")
                            .font(.system(size: 11, weight: .medium).monospacedDigit())
                            .opacity(0.7)
                    }
                    .foregroundColor(selected ? t.onAccent : t.text)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(selected ? t.accent : t.raised.opacity(0.45)))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(selected ? Color.clear : t.line, lineWidth: 1))
                }
                .buttonStyle(Pressable())
            }
        }
    }

    @ViewBuilder
    private var status: some View {
        let untagged = store.data.items.filter { !$0.tagged }.count
        if !store.tagging.isEmpty {
            HStack(spacing: 10) {
                ProgressView().tint(t.accent)
                Text("Cataloguing \(store.tagging.count) new piece\(store.tagging.count == 1 ? "" : "s")…")
                    .font(.system(size: 13, weight: .medium)).foregroundColor(t.sub)
            }
        } else if let e = store.errors[Store.tagErrorID], untagged > 0 {
            ErrorCard(text: e) {
                store.errors[Store.tagErrorID] = nil
                store.tagPending(force: true)
            }
        } else if untagged > 0, !store.hasKey {
            Text("Add your Claude API key in Me and your stylist will catalogue \(untagged == 1 ? "this piece" : "these \(untagged) pieces").")
                .font(.system(size: 13)).foregroundColor(t.faint)
        } else if untagged > 0, store.preparing.isEmpty {
            Button { store.tagPending(force: true) } label: {
                Label("Catalogue \(untagged) piece\(untagged == 1 ? "" : "s") now", systemImage: "sparkles")
                    .font(.system(size: 13, weight: .semibold)).foregroundColor(t.accent)
            }
        }
    }
}

struct AddItemsSheet: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var router: Router
    @Environment(\.theme) private var t
    @Environment(\.dismiss) private var dismiss
    @State private var picks: [PhotosPickerItem] = []
    @State private var showCamera = false
    @State private var loading = false
    @State private var added = 0

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 4) {
                        Kicker(text: "Add to your wardrobe")
                        Text("What are you adding?").font(Fonts.display(28)).foregroundColor(t.text)
                    }
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                        ForEach(Category.allCases) { c in tile(c) }
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        Kicker(text: "For the best results")
                        tip("square.on.square.dashed", "One piece per photo, laid flat or on a hanger.")
                        tip("sun.max", "Good, even light: colours are read from the photo.")
                        tip("rectangle.dashed", "A plain background helps. " + (cutoutsOnDevice ? "The background is lifted off on this iPhone." : "Or paste a cut-out: in Photos, touch and hold the piece and choose Copy Subject."))
                    }
                    .glass(16)
                    VStack(spacing: 10) {
                        if CameraPicker.available {
                            PrimaryButton(title: "Take a photo", icon: "camera.fill") { showCamera = true }
                        }
                        PhotosPicker(selection: $picks, maxSelectionCount: 20, matching: .images, preferredItemEncoding: .current) {
                            PickLabel(title: loading ? "Loading…" : "Choose photos (up to 20)", icon: "photo.on.rectangle.angled",
                                      primary: !CameraPicker.available)
                        }
                        .buttonStyle(Pressable())
                        .disabled(loading)
                        SecondaryButton(title: "Paste a cut-out", icon: "doc.on.clipboard") { paste() }
                    }
                    if added > 0 {
                        Text("\(added) added to \(router.category.title.lowercased()). Take another, or close.")
                            .font(.system(size: 13, weight: .medium)).foregroundColor(t.accent)
                    }
                    Text(store.hasKey ? "Each new piece is catalogued by your stylist (about \(Estimate.dollars(Estimate.tagging(items: 1, model: store.model))) each)."
                                      : "Pieces are catalogued once your Claude API key is added in Me.")
                        .font(.system(size: 12)).foregroundColor(t.faint)
                }
                .padding(20)
            }
            .screen()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
            }
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker(onPick: { img in
                store.addItems([.camera(img, Date())], category: router.category)
                added += 1
            }, onDone: { showCamera = false })
            .ignoresSafeArea()
        }
        .onChange(of: picks) { items in
            guard !items.isEmpty else { return }
            loading = true
            Task {
                let datas = await Picked.data(items)
                picks = []
                loading = false
                guard !datas.isEmpty else { return }
                store.addItems(datas.map { .file($0) }, category: router.category)
                store.say("Added \(datas.count) piece\(datas.count == 1 ? "" : "s")")
                dismiss()
            }
        }
    }

    private var cutoutsOnDevice: Bool {
        if #available(iOS 17.0, *) { return true }
        return false
    }

    private func paste() {
        guard let cut = Imaging.pastedCutout() else {
            store.say("No cut-out to paste", icon: "doc.on.clipboard")
            return
        }
        store.addItems([], cutouts: [cut], category: router.category)
        added += 1
    }

    private func tip(_ icon: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: icon).font(.system(size: 13, weight: .semibold)).foregroundColor(t.accent).frame(width: 18)
            Text(text).font(.system(size: 14)).foregroundColor(t.sub).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func tile(_ c: Category) -> some View {
        let selected = router.category == c
        return Button {
            Haptic.tap()
            router.category = c
        } label: {
            HStack(spacing: 12) {
                GlyphView(glyph: Glyph.of(c), line: 1.6).frame(width: 28, height: 28)
                Text(c.title).font(.system(size: 15, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 0)
            }
            .foregroundColor(selected ? t.onAccent : t.text)
            .padding(.horizontal, 14)
            .padding(.vertical, 16)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(selected ? t.accent : t.raised.opacity(0.45)))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(selected ? Color.clear : t.line, lineWidth: 1))
        }
        .buttonStyle(Pressable())
    }
}

struct ItemView: View {
    let id: UUID
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var router: Router
    @Environment(\.theme) private var t
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var note: String
    @State private var loaded: Bool
    @State private var confirmDelete = false

    /// The fields start with the piece's name and note here: on iOS 16 a screen opened together with a switch of
    /// tabs (a piece tapped in a look) is never told it appeared, so `onAppear` is only the fallback.
    init(id: UUID, start: WardrobeItem?) {
        self.id = id
        _name = State(initialValue: start?.name ?? "")
        _note = State(initialValue: start?.myNote ?? "")
        _loaded = State(initialValue: start != nil)
    }

    var body: some View {
        Group {
            if let item = store.item(id) {
                content(item)
            } else {
                EmptyState(icon: AnyView(GlyphView(glyph: .hanger)), title: "Not here", text: "This piece was removed.")
            }
        }
        .screen()
        .navigationTitle(store.item(id)?.code ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Menu {
                    Button { readAgain() } label: { Label("Read it again", systemImage: "sparkles") }
                    Button(role: .destructive) { confirmDelete = true } label: { Label("Remove from wardrobe", systemImage: "trash") }
                } label: { Image(systemName: "ellipsis.circle") }
            }
        }
        .confirmationDialog("Remove this piece and its photos?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Remove", role: .destructive) {
                dismiss()
                store.deleteItem(id)
            }
        }
        .onAppear {
            guard !loaded, let i = store.item(id) else { return }
            name = i.name
            note = i.myNote
            loaded = true
        }
        .onChange(of: store.item(id)?.name ?? "") { n in
            // The stylist named it while this screen was open.
            if name.isEmpty { name = n }
        }
    }

    private func readAgain() {
        store.updateItem(id) { $0.tagged = false }
        store.tagFailed.remove(id)
        store.tagPending(force: true)
        store.say("Reading it again", icon: "sparkles")
    }

    private func content(_ i: WardrobeItem) -> some View {
        ScrollViewReader { proxy in
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                PiecePicture(item: i, maxEdge: 1200, radius: 26)
                    .frame(height: 380)
                    .id("top")
                    .overlay(alignment: .topTrailing) {
                        Button {
                            Haptic.tap()
                            store.updateItem(id) { $0.favorite.toggle() }
                        } label: {
                            Image(systemName: i.favorite ? "heart.fill" : "heart")
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundColor(i.favorite ? t.accent : t.text)
                                .frame(width: 44, height: 44)
                                .floating(Circle())
                        }
                        .buttonStyle(Pressable())
                        .padding(12)
                    }
                VStack(alignment: .leading, spacing: 6) {
                    Kicker(text: "\(i.code) · \(i.category.title)")
                    TextField(store.tagging.contains(i.id) ? "Reading…" : "Name this piece", text: $name)
                        .font(Fonts.display(28))
                        .foregroundColor(t.text)
                        .onChange(of: name) { n in
                            guard loaded, n != store.item(id)?.name else { return }
                            store.updateItem(id) { $0.name = n }
                        }
                    if !i.kind.isEmpty { Text(i.kind.capitalizedFirst).font(.system(size: 15)).foregroundColor(t.sub) }
                }
                if !i.colors.isEmpty {
                    Flow(spacing: 12) { ForEach(Array(i.colors.enumerated()), id: \.offset) { _, c in ColorDot(color: c, size: 18) } }
                }
                details(i)
                if !i.notes.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Kicker(text: "Stylist's note")
                        Text(i.notes.capitalizedFirst).font(Fonts.display(17, .regular)).foregroundColor(t.text)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .glass(16)
                }
                VStack(alignment: .leading, spacing: 8) {
                    Kicker(text: "Your note")
                    TextField("Fit, condition, where it's from…", text: $note, axis: .vertical)
                        .lineLimit(1...4)
                        .font(.system(size: 15))
                        .foregroundColor(t.text)
                        .onChange(of: note) { n in
                            guard loaded else { return }
                            store.updateItem(id) { $0.myNote = n }
                        }
                    Text("Your stylist reads this too.").font(.system(size: 12)).foregroundColor(t.faint)
                }
                .glass(16)
                wear(i).id("wear")
                if !i.tagged, !store.tagging.contains(i.id) {
                    SecondaryButton(title: store.hasKey ? "Catalogue it now" : "Add your key in Me to catalogue it", icon: "sparkles") { readAgain() }
                        .disabled(!store.hasKey)
                }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 36)
        }
        .scrollDismissesKeyboard(.interactively)
        .onChange(of: router.scrollTarget) { target in
            guard let target = target else { return }
            withAnimation { proxy.scrollTo(target, anchor: .top) }
        }
        }
    }

    private func details(_ i: WardrobeItem) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            InfoRow(icon: "square.grid.3x3.fill", label: "Pattern", value: i.pattern)
            InfoRow(icon: "scribble.variable", label: "Fabric", value: i.fabric)
            InfoRow(icon: "ruler", label: "Fit", value: i.fit)
            InfoRow(icon: "leaf", label: "Season", value: i.season)
            if i.formality > 0 {
                HStack(spacing: 10) {
                    Image(systemName: "sparkles").font(.system(size: 13, weight: .semibold)).foregroundColor(t.accent).frame(width: 18)
                    Text("Formality").font(.system(size: 14, weight: .semibold)).foregroundColor(t.sub).frame(width: 86, alignment: .leading)
                    Meter(value: i.formality, of: 5)
                    Text(Catalog.formalityWord(i.formality)).font(.system(size: 13)).foregroundColor(t.sub)
                }
            }
            if i.warmth > 0 {
                HStack(spacing: 10) {
                    Image(systemName: "thermometer.medium").font(.system(size: 13, weight: .semibold)).foregroundColor(t.accent).frame(width: 18)
                    Text("Warmth").font(.system(size: 14, weight: .semibold)).foregroundColor(t.sub).frame(width: 86, alignment: .leading)
                    Meter(value: i.warmth, of: 3)
                    Text(Catalog.warmthWord(i.warmth)).font(.system(size: 13)).foregroundColor(t.sub)
                }
            }
            if !i.tagged, i.pattern.isEmpty, i.fabric.isEmpty {
                Text(store.tagging.contains(i.id) ? "Your stylist is reading this piece…" : "Not catalogued yet.")
                    .font(.system(size: 14)).foregroundColor(t.faint)
            }
        }
        .glass(16)
    }

    private func wear(_ i: WardrobeItem) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(i.worn == 0 ? "Not worn yet" : "Worn \(i.worn) time\(i.worn == 1 ? "" : "s")")
                    .font(.system(size: 15, weight: .semibold)).foregroundColor(t.text)
                if let last = i.lastWorn {
                    Text("Last worn \(Clock.ago(last))").font(.system(size: 13)).foregroundColor(t.faint)
                } else {
                    Text("Added \(Clock.ago(i.added))").font(.system(size: 13)).foregroundColor(t.faint)
                }
            }
            Spacer()
            let today = i.lastWorn.map { Calendar.current.isDateInToday($0) } ?? false
            Button {
                Haptic.success()
                store.wore([i.code])
            } label: {
                Label(today ? "Worn today" : "I wore it today", systemImage: today ? "checkmark" : "calendar.badge.plus")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(today ? t.sub : t.onAccent)
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .background(Capsule().fill(today ? t.raised.opacity(0.6) : t.accent))
            }
            .buttonStyle(Pressable())
            .disabled(today)
        }
        .glass(16)
    }
}
