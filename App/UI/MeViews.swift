import PhotosUI
import SwiftUI

struct MeView: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var router: Router
    @Environment(\.theme) private var t
    @State private var keyField = ""
    @State private var keyMessage: String?
    @State private var checking = false
    @State private var refPick: PhotosPickerItem?
    @State private var editLooks = false
    @State private var confirmRemoveKey = false
    @AppStorage(Pref.model) private var model = ClaudeModel.default
    @AppStorage(Pref.workspace) private var workspace = ""
    @AppStorage(Pref.learn) private var learn = true

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ScreenHeader(kicker: "What your stylist knows", title: "Me").id("top")
                    profile.id("profile")
                    looks.id("looks")
                    SectionTitle(text: "Theme", note: store.palette.name).id("theme")
                    themes
                    SectionTitle(text: "Claude").id("claude")
                    claude
                    SectionTitle(text: "Privacy").id("privacy")
                    privacy
                    Text("Vastra \(Bundle.main.version) · palettes by @pengsonal")
                        .font(.system(size: 12)).foregroundColor(t.faint)
                        .frame(maxWidth: .infinity).padding(.top, 6)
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
        .screen()
        .toolbar(.hidden, for: .navigationBar)
        .onChange(of: refPick) { item in
            guard let item = item else { return }
            Task {
                if let d = try? await item.loadTransferable(type: Data.self) { await store.setReference(d) }
                refPick = nil
            }
        }
        .confirmationDialog("Remove the API key from this iPhone?", isPresented: $confirmRemoveKey, titleVisibility: .visible) {
            Button("Remove key", role: .destructive) {
                store.removeKey()
                keyMessage = "Key removed."
            }
        }
    }

    private func binding(_ field: WritableKeyPath<StyleProfile, String>) -> Binding<String> {
        Binding(get: { store.data.profile[keyPath: field] }, set: { v in store.updateProfile { $0[keyPath: field] = v } })
    }

    private func field(_ label: String, _ placeholder: String, _ key: WritableKeyPath<StyleProfile, String>, multi: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.system(size: 13, weight: .semibold)).foregroundColor(t.sub)
            Group {
                if multi {
                    TextField(placeholder, text: binding(key), axis: .vertical).lineLimit(2...5)
                } else {
                    TextField(placeholder, text: binding(key))
                }
            }
            .font(.system(size: 15))
            .foregroundColor(t.text)
            .padding(.horizontal, 12).padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(t.raised.opacity(0.45)))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(t.line, lineWidth: 1))
        }
    }

    private var profile: some View {
        // Read here: the picker's label is built outside the main actor in newer SDKs.
        let hasReference = store.data.profile.hasReference
        let referenceFile = Store.referenceFile
        return VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 16) {
                PhotosPicker(selection: $refPick, matching: .images, preferredItemEncoding: .current) {
                    ZStack {
                        if hasReference {
                            StoredImage(path: referenceFile, maxEdge: 400, fill: true)
                        } else {
                            t.accent.opacity(0.12)
                            Image(systemName: "person.crop.rectangle").font(.system(size: 26)).foregroundColor(t.accent)
                        }
                    }
                    .frame(width: 84, height: 110)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(t.line, lineWidth: 1))
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text(store.data.profile.name.isEmpty ? "About you" : store.data.profile.name).font(Fonts.display(22)).foregroundColor(t.text)
                    Text("A full-length photo of you helps when you're dressed for an occasion before a mirror check.")
                        .font(.system(size: 12)).foregroundColor(t.faint).fixedSize(horizontal: false, vertical: true)
                    if store.data.profile.hasReference {
                        Button("Remove photo") { store.removeReference() }.font(.system(size: 12, weight: .semibold)).foregroundColor(t.accent)
                    }
                }
            }
            field("Name", "What should your stylist call you?", \.name)
            VStack(alignment: .leading, spacing: 6) {
                Text("You dress in").font(.system(size: 13, weight: .semibold)).foregroundColor(t.sub)
                HStack(spacing: 8) {
                    ForEach(["Menswear", "Womenswear", "Both"], id: \.self) { w in
                        ChoiceChip(text: w, selected: store.data.profile.wears == w) { store.updateProfile { $0.wears = w } }
                    }
                }
            }
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Height (cm)").font(.system(size: 13, weight: .semibold)).foregroundColor(t.sub)
                    TextField("178", text: Binding(get: { store.data.profile.heightCm > 0 ? "\(store.data.profile.heightCm)" : "" },
                                                  set: { v in store.updateProfile { $0.heightCm = Int(v.filter { $0.isNumber }.prefix(3)) ?? 0 } }))
                        .keyboardType(.numberPad)
                        .font(.system(size: 15))
                        .foregroundColor(t.text)
                        .padding(.horizontal, 12).padding(.vertical, 10)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(t.raised.opacity(0.45)))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(t.line, lineWidth: 1))
                }
                .frame(width: 120)
                field("City", "Bengaluru", \.city)
            }
            field("Your style, in your words", "Clean and minimal, no big logos. Never shorts for dinner.", \.style, multi: true)
            Text("The city is used for the weather at your occasions.").font(.system(size: 12)).foregroundColor(t.faint)
        }
        .glass(18)
    }

    private var looks: some View {
        let p = store.data.profile
        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Kicker(text: "Your colouring and shape")
                    Text(p.hasLooks ? (p.skinTone.isEmpty ? "Read" : p.skinTone.capitalizedFirst) : "Not read yet")
                        .font(Fonts.display(21)).foregroundColor(t.text)
                }
                Spacer()
                if let rgb = RGB(hex: p.skinHex) {
                    Circle().fill(Color(rgb)).frame(width: 40, height: 40)
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.25), lineWidth: 1))
                }
            }
            if !p.hasLooks && !editLooks {
                Text("Take a mirror check and your stylist fills this in: skin tone and undertone, contrast, body type, face shape, and the colours that suit you.")
                    .font(.system(size: 14)).foregroundColor(t.sub).fixedSize(horizontal: false, vertical: true)
            }
            if editLooks {
                field("Skin tone", "medium, wheatish", \.skinTone)
                field("Undertone", "warm, cool, neutral or olive", \.undertone)
                field("Contrast", "low, medium or high", \.contrast)
                field("Body type", "rectangle, trapezoid…", \.bodyType)
                field("Build", "slim, athletic…", \.build)
                field("Face shape", "oval, round, square…", \.faceShape)
                field("Facial fullness", "lean, balanced or full", \.facialFullness)
                field("Hair", "short, wavy, trimmed beard", \.hair)
            } else if p.hasLooks {
                VStack(alignment: .leading, spacing: 8) {
                    InfoRow(icon: "sun.haze.fill", label: "Undertone", value: p.undertone)
                    InfoRow(icon: "circle.lefthalf.filled", label: "Contrast", value: p.contrast)
                    InfoRow(icon: "figure.stand", label: "Body", value: [p.bodyType, p.build].filter { !$0.isEmpty }.joined(separator: ", "))
                    InfoRow(icon: "face.smiling", label: "Face", value: [p.faceShape, p.facialFullness.isEmpty ? "" : "\(p.facialFullness) fullness"].filter { !$0.isEmpty }.joined(separator: ", "))
                    InfoRow(icon: "comb.fill", label: "Hair", value: p.hair)
                }
            }
            if !p.bestColors.isEmpty {
                Text("Colours that suit you").font(.system(size: 13, weight: .semibold)).foregroundColor(t.sub)
                SwatchRow(colors: p.bestColors, size: 38)
            }
            if !p.avoidColors.isEmpty {
                Text("Keep away from your face").font(.system(size: 13, weight: .semibold)).foregroundColor(t.sub)
                SwatchRow(colors: p.avoidColors, size: 30)
            }
            if !p.learnedFrom.isEmpty {
                Text("From \(p.learnedFrom).").font(.system(size: 12)).foregroundColor(t.faint)
            }
            Toggle(isOn: $learn) {
                Text("Fill this in from mirror checks").font(.system(size: 14, weight: .medium)).foregroundColor(t.text)
            }
            .tint(t.accent)
            SecondaryButton(title: editLooks ? "Done" : "Edit by hand", icon: editLooks ? "checkmark" : "pencil") {
                withAnimation { editLooks.toggle() }
            }
        }
        .glass(18)
    }

    private var themes: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            ForEach(Palette.all) { p in
                ThemeTile(palette: p, selected: p.id == store.themeID) {
                    Haptic.tap()
                    withAnimation(.easeInOut(duration: 0.35)) { store.themeID = p.id }
                }
            }
        }
    }

    private var claude: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Circle().fill(store.hasKey ? t.accent : t.faint).frame(width: 9, height: 9)
                Text(store.hasKey ? "Your API key is saved on this iPhone" : "No API key yet")
                    .font(.system(size: 15, weight: .semibold)).foregroundColor(t.text)
                Spacer()
            }
            HStack(spacing: 8) {
                SecureField(store.hasKey ? "Paste a new key to replace it" : "Paste your key (sk-ant-…)", text: $keyField)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.system(size: 15))
                    .foregroundColor(t.text)
                    .padding(.horizontal, 12).padding(.vertical, 11)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(t.raised.opacity(0.45)))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(t.line, lineWidth: 1))
                Button {
                    if store.setKey(keyField) {
                        keyField = ""
                        keyMessage = "Saved. Checking it…"
                        Task { await check() }
                    } else {
                        keyMessage = "That doesn't look like an Anthropic API key (they start with sk-ant-)."
                    }
                } label: {
                    Text("Save").font(.system(size: 15, weight: .semibold)).foregroundColor(t.onAccent)
                        .padding(.horizontal, 16).padding(.vertical, 11)
                        .background(Capsule().fill(t.accent.opacity(keyField.trimmed.isEmpty ? 0.4 : 1)))
                }
                .disabled(keyField.trimmed.isEmpty)
            }
            if let m = keyMessage { Text(m).font(.system(size: 13)).foregroundColor(t.sub).fixedSize(horizontal: false, vertical: true) }
            if store.hasKey {
                HStack(spacing: 10) {
                    SecondaryButton(title: checking ? "Checking…" : "Check the key", icon: "checkmark.shield") { Task { await check() } }
                    SecondaryButton(title: "Remove", icon: "trash", color: t.accent) { confirmRemoveKey = true }
                }
            }
            Text("Create a key at platform.claude.com under API keys. Requests are billed to your Anthropic account.")
                .font(.system(size: 12)).foregroundColor(t.faint).fixedSize(horizontal: false, vertical: true)

            Rectangle().fill(t.line).frame(height: 1)
            Kicker(text: "Model")
            VStack(spacing: 8) {
                ForEach(ClaudeModel.all) { m in
                    Button {
                        Haptic.tap()
                        model = m.id
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: model == m.id ? "largecircle.fill.circle" : "circle")
                                .font(.system(size: 18)).foregroundColor(model == m.id ? t.accent : t.faint)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(m.name).font(.system(size: 15, weight: .semibold)).foregroundColor(t.text)
                                Text(m.note).font(.system(size: 12)).foregroundColor(t.faint)
                            }
                            Spacer()
                            Text(Estimate.dollars(Estimate.ask(items: max(store.data.items.count, 20), model: m.id)) + " / occasion")
                                .font(.system(size: 11, weight: .medium)).foregroundColor(t.faint)
                        }
                        .padding(.vertical, 4)
                    }
                    .buttonStyle(Pressable())
                }
            }
            Rectangle().fill(t.line).frame(height: 1)
            VStack(alignment: .leading, spacing: 6) {
                Text("Workspace ID (only if your key needs one)").font(.system(size: 13, weight: .semibold)).foregroundColor(t.sub)
                TextField("wrkspc_…", text: $workspace)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.system(size: 15))
                    .foregroundColor(t.text)
                    .padding(.horizontal, 12).padding(.vertical, 10)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(t.raised.opacity(0.45)))
            }
            HStack {
                Text("Spent this month").font(.system(size: 14)).foregroundColor(t.sub)
                Spacer()
                Text(Estimate.dollars(store.spentThisMonth)).font(.system(size: 15, weight: .semibold).monospacedDigit()).foregroundColor(t.text)
            }
            Text("If Claude declines a request on safety grounds, Anthropic's server retries it on another Claude model by itself (server-side fallback).")
                .font(.system(size: 12)).foregroundColor(t.faint).fixedSize(horizontal: false, vertical: true)
        }
        .glass(18)
    }

    private func check() async {
        checking = true
        keyMessage = await store.checkKey()
        checking = false
        store.tagPending(force: true)
    }

    private var privacy: some View {
        VStack(alignment: .leading, spacing: 12) {
            privacyRow("iphone", "Your photos, wardrobe and profile stay on this iPhone, in the app's own folder.")
            privacyRow("sparkles", "A mirror check or an occasion sends the photos, your wardrobe pictures and your notes to Anthropic's Claude API, with your key.")
            privacyRow("magnifyingglass", "Venue photos: only the venue's name and area go to Bing image search.")
            privacyRow("cloud.sun", "Weather: only the city goes to Open-Meteo.")
            privacyRow("hand.raised", "No account, no tracking, no analytics.")
        }
        .glass(18)
    }

    private func privacyRow(_ icon: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: icon).font(.system(size: 13, weight: .semibold)).foregroundColor(t.accent).frame(width: 20)
            Text(text).font(.system(size: 14)).foregroundColor(t.sub).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// A theme, shown in its own colours.
struct ThemeTile: View {
    @Environment(\.theme) private var t
    let palette: Palette
    let selected: Bool
    let action: () -> Void

    var body: some View {
        let own = Theme(palette)
        Button(action: action) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: -9) {
                    ForEach(palette.swatches, id: \.self) { h in
                        Circle().fill(Color(hex: h)).frame(width: 26, height: 26)
                            .overlay(Circle().strokeBorder(own.bg, lineWidth: 2))
                    }
                }
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(palette.name).font(Fonts.display(18)).foregroundColor(own.text)
                        Spacer()
                        if selected { Image(systemName: "checkmark.circle.fill").foregroundColor(own.accent) }
                    }
                    Text(palette.mood).font(.system(size: 12)).foregroundColor(own.sub)
                }
                Capsule().fill(own.accent).frame(width: 46, height: 6)
            }
            .padding(14)
            .background(
                ZStack {
                    own.bg
                    RadialGradient(colors: [own.glowA.opacity(0.35), own.glowA.opacity(0)], center: .topTrailing, startRadius: 0, endRadius: 140)
                    RadialGradient(colors: [own.glowB.opacity(0.3), own.glowB.opacity(0)], center: .bottomLeading, startRadius: 0, endRadius: 140)
                }
            )
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(selected ? own.accent : t.line, lineWidth: selected ? 2 : 1))
        }
        .buttonStyle(Pressable())
    }
}
