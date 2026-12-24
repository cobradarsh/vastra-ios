import PhotosUI
import SwiftUI

/// The label of a photo button (a PhotosPicker needs a label, not a button).
struct PickLabel: View {
    @Environment(\.theme) private var t
    let title: String
    let icon: String
    var primary = false

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon).font(.system(size: 15, weight: .semibold))
            Text(title).lineLimit(1).minimumScaleFactor(0.8)
        }
        .font(.system(size: primary ? 17 : 15, weight: .semibold))
        .foregroundColor(primary ? t.onAccent : t.text)
        .frame(maxWidth: .infinity)
        .padding(.vertical, primary ? 15 : 13)
        .background(Capsule().fill(primary ? t.accent : t.raised.opacity(0.7)))
        .overlay(Capsule().strokeBorder(primary ? Color.clear : t.line, lineWidth: 1))
    }
}

struct MirrorView: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var router: Router
    @Environment(\.theme) private var t
    @State private var occasion = ""
    @State private var showCamera = false
    @State private var pick: PhotosPickerItem?

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ScreenHeader(kicker: "Mirror check", title: "How do I look?").id("top")
                    if !store.hasKey || store.data.items.count < 3 { SetupCard() }
                    if let p = router.pendingLook { pending(p) }
                    capture.id("capture")
                    if !store.data.checks.isEmpty {
                        SectionTitle(text: "Recent checks", note: "\(store.data.checks.count)").id("recent")
                        ForEach(store.sortedChecks) { c in
                            Button { router.mirrorPath.append(.check(c.id, zoom: true)) } label: { CheckRow(check: c) }
                                .buttonStyle(Pressable())
                        }
                    }
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 32)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: router.scrollTarget) { target in
                guard let target = target else { return }
                withAnimation { proxy.scrollTo(target, anchor: .top) }
            }
        }
        .screen()
        .toolbar(.hidden, for: .navigationBar)
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker(onPick: { img in begin(.camera(img, Date())) }, onDone: { showCamera = false })
                .ignoresSafeArea()
        }
        .onChange(of: pick) { item in
            guard let item = item else { return }
            Task {
                let d = try? await item.loadTransferable(type: Data.self)
                pick = nil
                begin(d.map { .file($0) })
            }
        }
        .onAppear { if let p = router.pendingLook, occasion.isEmpty { occasion = p.occasion } }
        .onChange(of: router.pendingLook) { p in if let p = p { occasion = p.occasion } }
    }

    private func begin(_ photo: PhotoSource?) {
        guard let photo = photo else { return }
        let p = router.pendingLook
        let id = store.startCheck(photo: photo, occasion: occasion, askID: p?.askID, look: p?.look)
        router.pendingLook = nil
        occasion = ""
        router.mirrorPath.append(.check(id))
    }

    private var capture: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 14) {
                GlyphView(glyph: .mirror, line: 1.5)
                    .frame(width: 30, height: 30)
                    .foregroundColor(t.accent)
                    .padding(14)
                    .background(Circle().fill(t.accent.opacity(0.14)))
                VStack(alignment: .leading, spacing: 4) {
                    Text("Full length, in the mirror").font(Fonts.display(20)).foregroundColor(t.text)
                    Text("Shoes in the frame, phone at chest height. Daylight from a window shows true colours.")
                        .font(.system(size: 13)).foregroundColor(t.sub).fixedSize(horizontal: false, vertical: true)
                }
            }
            TextField("Where are you going? (optional)", text: $occasion, axis: .vertical)
                .lineLimit(1...3)
                .font(.system(size: 15))
                .foregroundColor(t.text)
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(t.raised.opacity(0.5)))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(t.line, lineWidth: 1))
            HStack(spacing: 10) {
                if CameraPicker.available {
                    PrimaryButton(title: "Camera", icon: "camera.fill") { showCamera = true }
                }
                PhotosPicker(selection: $pick, matching: .images, preferredItemEncoding: .current) {
                    PickLabel(title: CameraPicker.available ? "Photos" : "Choose a photo", icon: "photo.on.rectangle", primary: !CameraPicker.available)
                }
                .buttonStyle(Pressable())
            }
            Text(store.hasKey ? "About \(Estimate.dollars(Estimate.mirror(items: store.data.items.count, model: store.model))) a check with \(ClaudeModel.named(store.model).name). Your photo goes only to Anthropic."
                              : "Add your Claude API key in Me to get a check.")
                .font(.system(size: 12)).foregroundColor(t.faint)
        }
        .glass(18)
    }

    private func pending(_ p: PendingLook) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Kicker(text: "Checking a look")
                Spacer()
                Button { router.pendingLook = nil } label: {
                    Image(systemName: "xmark").font(.system(size: 12, weight: .bold)).foregroundColor(t.sub)
                        .padding(7).background(Circle().fill(t.raised.opacity(0.6)))
                }
            }
            Text(p.look.title).font(Fonts.display(21)).foregroundColor(t.text)
            Text("For: \(p.occasion)").font(.system(size: 13)).foregroundColor(t.sub).lineLimit(2)
            RefStrip(codes: p.look.codes)
            Text("Put it on and take the photo below: I'll check how it came out on you.")
                .font(.system(size: 13)).foregroundColor(t.faint)
        }
        .glass(16, tint: t.accent.opacity(0.16))
    }
}

/// First steps, until there is a key and a few pieces.
struct SetupCard: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var router: Router
    @Environment(\.theme) private var t

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Kicker(text: "Getting started")
            Text("Three things, once").font(Fonts.display(21)).foregroundColor(t.text)
            step(1, done: store.hasKey, title: "Add your Claude API key", detail: "In Me. It stays on this phone.") {
                router.tab = .me
            }
            step(2, done: store.data.items.count >= 3, title: "Photograph your wardrobe",
                 detail: store.data.items.isEmpty ? "One piece per photo: tops, bottoms, shoes, accessories." : "\(store.data.items.count) so far. Keep going.") {
                router.tab = .wardrobe
                router.showAdd = true
            }
            step(3, done: store.data.profile.hasLooks || !store.data.checks.isEmpty, title: "Take your first mirror check",
                 detail: "I'll learn your colouring and shape from it.") {
                router.scroll(to: "capture")
            }
        }
        .glass(18)
    }

    private func step(_ n: Int, done: Bool, title: String, detail: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                ZStack {
                    Circle().fill(done ? t.accent : t.raised.opacity(0.8)).frame(width: 30, height: 30)
                    if done {
                        Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundColor(t.onAccent)
                    } else {
                        Text("\(n)").font(.system(size: 14, weight: .bold, design: .rounded)).foregroundColor(t.text)
                    }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 15, weight: .semibold)).foregroundColor(done ? t.sub : t.text)
                        .strikethrough(done, color: t.faint)
                    Text(detail).font(.system(size: 12)).foregroundColor(t.faint)
                }
                Spacer()
                if !done { Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundColor(t.faint) }
            }
        }
        .buttonStyle(Pressable())
        .disabled(done)
    }
}

struct CheckRow: View {
    @EnvironmentObject private var store: Store
    @Environment(\.theme) private var t
    let check: MirrorCheck

    var body: some View {
        HStack(spacing: 14) {
            StoredImage(path: check.photoFile, maxEdge: 300, fill: true)
                .frame(width: 62, height: 84, alignment: .top)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .zoomSource(check.id, radius: 14)
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(Fonts.display(17)).foregroundColor(t.text).lineLimit(2)
                if !check.occasion.isEmpty || !check.lookTitle.isEmpty {
                    Text(check.lookTitle.isEmpty ? check.occasion : "\(check.lookTitle) · \(check.occasion)")
                        .font(.system(size: 13)).foregroundColor(t.sub).lineLimit(1)
                }
                Text("\(Clock.ago(check.date).capitalizedFirst), \(Clock.time(check.date))").font(.system(size: 12)).foregroundColor(t.faint)
            }
            Spacer(minLength: 4)
            if let r = check.report {
                ScoreRing(score: r.score, size: 46)
            } else if store.progress[check.id] != nil || check.status == .running || check.status == .pending {
                ProgressView().tint(t.accent)
            } else if check.status == .failed {
                Image(systemName: "exclamationmark.circle").foregroundColor(t.accent)
            }
        }
        .glass(12)
    }

    private var title: String {
        if let r = check.report { return r.headline.isEmpty ? "Checked" : r.headline }
        switch check.status {
        case .failed: return "Not checked yet"
        default: return "Checking…"
        }
    }
}

struct CheckView: View {
    let id: UUID
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var router: Router
    @Environment(\.theme) private var t
    @Environment(\.dismiss) private var dismiss
    @State private var confirmDelete = false

    var body: some View {
        Group {
            if let c = store.check(id) {
                content(c)
            } else {
                EmptyState(icon: AnyView(GlyphView(glyph: .mirror)), title: "Not here", text: "This check was deleted.")
            }
        }
        .screen()
        .navigationTitle("Mirror check")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Menu {
                    Button(role: .destructive) { confirmDelete = true } label: { Label("Delete this check", systemImage: "trash") }
                } label: { Image(systemName: "ellipsis.circle") }
            }
        }
        .confirmationDialog("Delete this check and its photo?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                dismiss()
                store.deleteCheck(id)
            }
        }
    }

    private func content(_ c: MirrorCheck) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    hero(c).id("top")
                    if c.report == nil, store.progress[c.id] != nil || c.status == .running || c.status == .pending {
                        working(c)
                    }
                    if c.status == .failed, c.report == nil {
                        ErrorCard(text: c.error.isEmpty ? "Something went wrong." : c.error) { store.retryCheck(c.id) }
                    }
                    if let r = c.report { report(r, c) }
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 40)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: router.scrollTarget) { target in
                guard let target = target else { return }
                withAnimation { proxy.scrollTo(target, anchor: .top) }
            }
        }
    }

    private func hero(_ c: MirrorCheck) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            photo(c)
            if let r = c.report {
                HStack(alignment: .center, spacing: 14) {
                    VStack(alignment: .leading, spacing: 6) {
                        Kicker(text: Clock.day(c.date) + " · " + Clock.time(c.date))
                        Text(r.headline).font(Fonts.display(27)).foregroundColor(t.text)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    ScoreRing(score: r.score, size: 72)
                }
                .padding(.horizontal, 2)
            }
        }
        .padding(.top, 6)
    }

    /// The whole photo, head to shoes: as wide as the page, or narrower when a tall photo would push the verdict
    /// off the screen.
    private func photo(_ c: MirrorCheck) -> some View {
        let shape = RoundedRectangle(cornerRadius: Corner.card, style: .continuous)
        let ratio = store.images.ratio(c.photoFile) ?? 0.75
        return StoredImage(path: c.photoFile, maxEdge: 1920, fill: true)
            .overlay { if c.report == nil, c.status != .failed { Scan() } }
            .aspectRatio(ratio, contentMode: .fit)
            .clipShape(shape)
            .overlay(shape.strokeBorder(t.line, lineWidth: 1))
            .frame(maxWidth: 560 * ratio)
            .frame(maxWidth: .infinity)
    }

    private func working(_ c: MirrorCheck) -> some View {
        let p = store.progress[c.id]
        let steps: [(String, Bool, Bool)] = {
            let reading = store.images.exists(c.photoFile)
            let writing = (p?.written ?? 0) > 0
            return [("Reading your photo", reading, !reading),
                    ("Light, colouring and proportions", writing, reading && !writing),
                    ("Writing your report", false, writing)]
        }()
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Kicker(text: "Your stylist is looking")
                Spacer()
                if let s = p?.started {
                    TimelineView(.periodic(from: s, by: 1)) { ctx in
                        Text("\(max(0, Int(ctx.date.timeIntervalSince(s)))) s").font(.system(size: 12, weight: .semibold).monospacedDigit()).foregroundColor(t.faint)
                    }
                }
            }
            ForEach(Array(steps.enumerated()), id: \.offset) { _, s in
                HStack(spacing: 10) {
                    ZStack {
                        if s.1 {
                            Image(systemName: "checkmark.circle.fill").foregroundColor(t.accent)
                        } else if s.2 {
                            ProgressView().scaleEffect(0.7).tint(t.accent)
                        } else {
                            Circle().strokeBorder(t.faint, lineWidth: 1.5).frame(width: 14, height: 14)
                        }
                    }
                    .frame(width: 20)
                    Text(s.0).font(.system(size: 14, weight: s.2 ? .semibold : .regular)).foregroundColor(s.1 || s.2 ? t.text : t.faint)
                }
            }
            if let p = p, !(p.title.isEmpty && p.notes.isEmpty) { LiveNotes(progress: p).padding(.top, 2) }
            Text("Usually 30 to 60 seconds. \(BackgroundTime.leaving(store.runsOn.contains(c.id)))").font(.system(size: 12)).foregroundColor(t.faint)
                .fixedSize(horizontal: false, vertical: true)
        }
        .glass(16)
    }

    @ViewBuilder
    private func report(_ r: MirrorReport, _ c: MirrorCheck) -> some View {
        if !r.summary.isEmpty {
            RefText(text: r.summary, font: Fonts.display(19, .regular))
                .padding(.horizontal, 2)
        }
        let tags = [c.lookTitle, c.occasion, c.weather?.short ?? "", c.weather?.light ?? ""].filter { !$0.isEmpty }
        if !tags.isEmpty {
            Flow(spacing: 6) { ForEach(tags, id: \.self) { Tag(text: $0) } }
        }
        if !r.working.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Kicker(text: "What's working")
                Bullets(items: r.working, icon: "checkmark", iconSize: 11)
            }
            .glass(16)
        }
        if !r.tweaks.isEmpty {
            SectionTitle(text: "Tweaks", note: "\(r.tweaks.count)").id("tweaks")
            ForEach(Array(r.tweaks.enumerated()), id: \.offset) { _, tw in TweakCard(tweak: tw) }
        }
        if !r.swaps.isEmpty {
            SectionTitle(text: "Swaps").id("swaps")
            ForEach(Array(r.swaps.enumerated()), id: \.offset) { _, s in SwapCard(swap: s) }
        }
        if !r.finishingTouch.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Kicker(text: "Finishing touch")
                RefText(text: r.finishingTouch)
                RefStrip(codes: Catalog.refs(in: r.finishingTouch))
            }
            .glass(16)
        }
        if !r.bestColors.isEmpty || !r.avoidColors.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Kicker(text: "Your colours")
                if !r.bestColors.isEmpty { SwatchRow(colors: r.bestColors) }
                if !r.avoidColors.isEmpty {
                    Text("Keep away from your face").font(.system(size: 13, weight: .semibold)).foregroundColor(t.sub).padding(.top, 2)
                    SwatchRow(colors: r.avoidColors, size: 34)
                }
            }
            .glass(16)
            .id("colours")
        }
        if !r.grooming.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Kicker(text: "Grooming")
                Bullets(items: r.grooming)
            }
            .glass(16)
        }
        readCard(r, c).id("read")
        if !r.lightRead.isEmpty || !r.photoNote.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Kicker(text: "The light and the photo")
                if !r.lightRead.isEmpty { Text(r.lightRead).font(.system(size: 14)).foregroundColor(t.text).fixedSize(horizontal: false, vertical: true) }
                if !r.photoNote.isEmpty {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "camera").foregroundColor(t.accent).font(.system(size: 13))
                        Text(r.photoNote).font(.system(size: 14)).foregroundColor(t.sub).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .glass(16)
        }
        UsageLine(usage: c.usage, model: c.model)
        FollowUps(turns: c.thread, progress: c.report == nil ? nil : store.progress[c.id], error: store.errors[c.id],
                  placeholder: "Would a blazer help?", retry: { store.retryCheck(c.id) },
                  send: { store.checkFollowUp(c.id, $0) }) { _ in EmptyView() }
            .id("followup")
    }

    private func readCard(_ r: MirrorReport, _ c: MirrorCheck) -> some View {
        let me = r.me
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Kicker(text: "How I read you")
                Spacer()
                if let rgb = RGB(hex: me.skinHex) {
                    Circle().fill(Color(rgb)).frame(width: 22, height: 22)
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.25), lineWidth: 1))
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                InfoRow(icon: "drop.fill", label: "Skin", value: me.skinTone)
                InfoRow(icon: "sun.haze.fill", label: "Undertone", value: me.undertone)
                InfoRow(icon: "circle.lefthalf.filled", label: "Contrast", value: me.contrast)
                InfoRow(icon: "figure.stand", label: "Body", value: [me.bodyType, me.build].filter { !$0.isEmpty }.joined(separator: ", "))
                InfoRow(icon: "face.smiling", label: "Face", value: [me.faceShape, me.facialFullness.isEmpty ? "" : "\(me.facialFullness) fullness"].filter { !$0.isEmpty }.joined(separator: ", "))
                InfoRow(icon: "comb.fill", label: "Hair", value: me.hair)
                InfoRow(icon: "ruler", label: "Height", value: me.heightRead)
            }
            SecondaryButton(title: "Use this read for my profile", icon: "person.crop.circle.badge.checkmark") {
                store.useRead(of: c.id)
            }
        }
        .glass(16)
    }
}

struct TweakCard: View {
    @Environment(\.theme) private var t
    let tweak: Tweak

    private var when: (String, String) {
        switch tweak.when.lowercased() {
        case "now": return ("Before you leave", "bolt.fill")
        case "tailor": return ("Tailor", "scissors")
        default: return ("Next time", "calendar")
        }
    }

    private var impactColor: Color {
        switch tweak.impact.lowercased() {
        case "high": return t.accent
        case "medium": return t.soft
        default: return t.faint
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Circle().fill(impactColor).frame(width: 9, height: 9)
                Text(tweak.title).font(.system(size: 16, weight: .semibold)).foregroundColor(t.text)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 6)
                Tag(text: when.0, icon: when.1, color: tweak.when.lowercased() == "now" ? t.accent : nil)
            }
            RefText(text: tweak.detail, font: .system(size: 14), color: t.sub)
                .padding(.leading, 19)
            RefStrip(codes: Catalog.refs(in: tweak.detail)).padding(.leading, 19)
        }
        .glass(14)
    }
}

struct SwapCard: View {
    @EnvironmentObject private var store: Store
    @Environment(\.theme) private var t
    let swap: Swap

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Kicker(text: "Instead of", color: t.faint)
                    Text(swap.replace.capitalizedFirst).font(.system(size: 15, weight: .semibold)).foregroundColor(t.text)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "arrow.right").font(.system(size: 14, weight: .bold)).foregroundColor(t.accent)
                if !swap.code.isEmpty {
                    VStack(spacing: 4) {
                        ItemThumb(code: swap.code, size: 54, label: false)
                        Text(store.item(code: swap.code)?.displayName ?? swap.code)
                            .font(.system(size: 11, weight: .semibold)).foregroundColor(t.sub).lineLimit(2)
                            .multilineTextAlignment(.center).frame(width: 84)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 4) {
                        Kicker(text: "Worth buying")
                        Text(swap.with.capitalizedFirst).font(.system(size: 14, weight: .semibold)).foregroundColor(t.text)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            if !swap.why.isEmpty { RefText(text: swap.why, font: .system(size: 14), color: t.sub) }
        }
        .glass(14)
    }
}
