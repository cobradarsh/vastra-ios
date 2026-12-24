import PhotosUI
import SwiftUI

/// A photo of the place the owner added, with the small copy shown in the form.
struct OwnPhoto: Identifiable {
    let id = UUID()
    let data: Data
    let small: UIImage?

    static func made(_ data: Data) -> OwnPhoto {
        OwnPhoto(data: data, small: ImageOps.upright(data, maxEdge: 360).map { UIImage(cgImage: $0) })
    }
}

struct AskView: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var router: Router
    @Environment(\.theme) private var t
    @State private var occasion = ""
    @State private var activities: [String] = []
    @State private var otherActivity = ""
    @State private var when = AskView.evening(daysAhead: 0)
    @State private var whenChoice = "auto"
    @State private var ownPicks: [PhotosPickerItem] = []
    @State private var ownPhotos: [OwnPhoto] = []
    @FocusState private var focused: Bool

    static let activityChoices: [(String, String)] = [
        ("Dinner", "fork.knife"), ("Drinks", "wineglass"), ("Dancing", "music.note"), ("Bowling", "figure.bowling"),
        ("Walking", "figure.walk"), ("Rooftop", "building.2"), ("Floor seating", "square.grid.2x2"), ("Live music", "music.mic"),
    ]

    static let examples = ["A date at Bier Library, Koramangala", "Office presentation tomorrow", "Cousin's sangeet on Saturday",
                           "Sunday brunch with old friends"]

    /// 8 PM today (or in an hour, when it is later than that), or 8 PM a few days ahead.
    static func evening(daysAhead: Int, now: Date = Date()) -> Date {
        let cal = Calendar.current
        let day = cal.date(byAdding: .day, value: daysAhead, to: cal.startOfDay(for: now)) ?? now
        let eight = cal.date(bySettingHour: 20, minute: 0, second: 0, of: day) ?? day
        if daysAhead == 0, eight < now.addingTimeInterval(30 * 60) {
            let soon = now.addingTimeInterval(3600)
            let m = cal.component(.minute, from: soon)
            return cal.date(byAdding: .minute, value: m < 30 ? 30 - m : 60 - m, to: soon) ?? soon
        }
        return eight
    }

    private var guessed: Date? { Catalog.guessWhen(occasion) }

    private var activityText: String {
        (activities + [otherActivity.trimmed]).filter { !$0.isEmpty }.joined(separator: ", ")
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ScreenHeader(kicker: "Ask your stylist", title: "Where to?").id("top")
                    composer.id("composer")
                    if !store.data.asks.isEmpty {
                        SectionTitle(text: "Your occasions", note: "\(store.data.asks.count)").id("list")
                        ForEach(store.sortedAsks) { a in
                            Button { router.askPath.append(.ask(a.id)) } label: { AskRow(ask: a) }
                                .buttonStyle(Pressable())
                        }
                    }
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 32)
                .animation(.spring(response: 0.38, dampingFraction: 0.86), value: occasion.trimmed.isEmpty)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: router.scrollTarget) { target in
                guard let target = target else { return }
                withAnimation { proxy.scrollTo(target, anchor: .top) }
            }
        }
        .screen()
        .toolbar(.hidden, for: .navigationBar)
        .onChange(of: occasion) { _ in
            if whenChoice == "auto" { when = guessed ?? AskView.evening(daysAhead: 0) }
        }
        .onChange(of: ownPicks) { items in
            guard !items.isEmpty else { return }
            Task {
                let datas = await Picked.data(items)
                let made = await Task.detached(priority: .userInitiated) { datas.map(OwnPhoto.made) }.value
                ownPicks = []
                ownPhotos = Array((ownPhotos + made).prefix(4))
            }
        }
    }

    private func step(_ n: Int, _ title: String, optional: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(n)")
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundColor(t.onAccent)
                .frame(width: 22, height: 22)
                .background(Circle().fill(t.accent))
            Text(title).font(Fonts.display(19)).foregroundColor(t.text)
            if optional { Text("optional").font(.system(size: 12)).foregroundColor(t.faint) }
        }
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 16) {
            step(1, "What's the occasion?")
            TextField("A date at Bier Library, Koramangala", text: $occasion, axis: .vertical)
                .lineLimit(2...5)
                .font(.system(size: 17))
                .foregroundColor(t.text)
                .focused($focused)
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(t.raised.opacity(0.5)))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(focused ? t.accent.opacity(0.7) : t.line, lineWidth: 1))
            if occasion.trimmed.isEmpty {
                Flow(spacing: 8) {
                    ForEach(AskView.examples, id: \.self) { e in
                        Button { occasion = e } label: {
                            Text(e).font(.system(size: 13, weight: .medium)).foregroundColor(t.sub)
                                .padding(.horizontal, 12).padding(.vertical, 8)
                                .background(Capsule().fill(t.text.opacity(0.07)))
                        }
                        .buttonStyle(Pressable())
                    }
                }
                Text("Name the place if there is one: I'll look it up, see photos of it, check the weather and the light, then dress you from your wardrobe.")
                    .font(.system(size: 13)).foregroundColor(t.faint).fixedSize(horizontal: false, vertical: true)
            } else {
                divider
                step(2, "Anything you'll be doing?", optional: true)
                Flow(spacing: 8) {
                    ForEach(AskView.activityChoices, id: \.0) { a in
                        ChoiceChip(text: a.0, icon: a.1, selected: activities.contains(a.0)) {
                            if let i = activities.firstIndex(of: a.0) { activities.remove(at: i) } else { activities.append(a.0) }
                        }
                    }
                }
                TextField("Something else? (a long walk, a temple visit…)", text: $otherActivity)
                    .font(.system(size: 15))
                    .foregroundColor(t.text)
                    .padding(.horizontal, 14).padding(.vertical, 11)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(t.raised.opacity(0.4)))
                divider
                step(3, "When?")
                Flow(spacing: 8) {
                    if let g = guessed {
                        ChoiceChip(text: Clock.format(g, "EEE h:mm a"), icon: "wand.and.stars", selected: whenChoice == "auto") {
                            whenChoice = "auto"; when = g
                        }
                    }
                    ChoiceChip(text: "Tonight", selected: whenChoice == "tonight") {
                        whenChoice = "tonight"; when = AskView.evening(daysAhead: 0)
                    }
                    ChoiceChip(text: "Tomorrow evening", selected: whenChoice == "tomorrow") {
                        whenChoice = "tomorrow"; when = AskView.evening(daysAhead: 1)
                    }
                    ChoiceChip(text: "Pick…", icon: "calendar", selected: whenChoice == "pick") { whenChoice = "pick" }
                }
                if whenChoice == "pick" {
                    DatePicker("Date and time", selection: $when, in: Date().addingTimeInterval(-3600)..., displayedComponents: [.date, .hourAndMinute])
                        .datePickerStyle(.compact)
                        .font(.system(size: 15))
                        .foregroundColor(t.text)
                }
                Text(Clock.long(when)).font(.system(size: 13, weight: .medium)).foregroundColor(t.sub)
                divider
                step(4, "Your photos of the place", optional: true)
                Text("I'll find photos online. Add your own if you have them (a menu card, the entrance, a friend's picture).")
                    .font(.system(size: 13)).foregroundColor(t.faint).fixedSize(horizontal: false, vertical: true)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(ownPhotos) { p in
                            ZStack(alignment: .topTrailing) {
                                if let img = p.small {
                                    Image(uiImage: img).resizable().aspectRatio(contentMode: .fill)
                                        .frame(width: 74, height: 74).clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                }
                                Button { ownPhotos.removeAll { $0.id == p.id } } label: {
                                    Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).foregroundColor(t.text)
                                        .padding(5).background(Circle().fill(t.bg.opacity(0.75)))
                                }
                                .padding(4)
                            }
                        }
                        if ownPhotos.count < 4 {
                            PhotosPicker(selection: $ownPicks, maxSelectionCount: 4 - ownPhotos.count, matching: .images,
                                         preferredItemEncoding: .current) {
                                Image(systemName: "plus").font(.system(size: 18, weight: .semibold)).foregroundColor(t.sub)
                                    .frame(width: 74, height: 74)
                                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(t.line, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])))
                            }
                        }
                    }
                }
                PrimaryButton(title: "Style me", icon: "sparkles") { go() }
                    .disabled(!store.hasKey)
                    .padding(.top, 4)
                Text(store.hasKey ? "About \(Estimate.dollars(Estimate.ask(items: store.data.items.count, model: store.model))) with \(ClaudeModel.named(store.model).name), including a few web searches."
                                  : "Add your Claude API key in Me first.")
                    .font(.system(size: 12)).foregroundColor(t.faint)
                    .frame(maxWidth: .infinity, alignment: .center)
            }
        }
        .glass(18)
    }

    private var divider: some View { Rectangle().fill(t.line).frame(height: 1).padding(.vertical, 2) }

    private func go() {
        let text = occasion.trimmed
        guard !text.isEmpty else { return }
        focused = false
        Haptic.tap()
        let id = store.startAsk(occasion: text, activity: activityText, when: when, own: ownPhotos.map { $0.data })
        occasion = ""
        activities = []
        otherActivity = ""
        ownPhotos = []
        whenChoice = "auto"
        router.askPath.append(.ask(id))
    }
}

struct AskRow: View {
    @EnvironmentObject private var store: Store
    @Environment(\.theme) private var t
    let ask: AskSession

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                if let p = cover {
                    StoredImage(path: p, maxEdge: 300, fill: true)
                } else {
                    t.accent.opacity(0.14)
                    GlyphView(glyph: .sparkle, line: 1.4).foregroundColor(t.accent).padding(18)
                }
            }
            .frame(width: 62, height: 62)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            VStack(alignment: .leading, spacing: 4) {
                Text(ask.occasion).font(Fonts.display(17)).foregroundColor(t.text).lineLimit(2)
                Text(Clock.format(ask.when, "EEE d MMM, h:mm a")).font(.system(size: 12)).foregroundColor(t.faint)
                status
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundColor(t.faint)
        }
        .glass(12)
    }

    private var cover: String? {
        let used = Set(ask.result?.photosUsed ?? [])
        return (ask.photos.first { used.contains($0.label) } ?? ask.photos.first)?.file
    }

    @ViewBuilder
    private var status: some View {
        if let r = ask.result {
            Text("\(r.looks.count) look\(r.looks.count == 1 ? "" : "s")\(ask.venue?.found == true ? " · \(ask.venue?.name ?? "")" : "")")
                .font(.system(size: 12, weight: .semibold)).foregroundColor(t.accent).lineLimit(1)
        } else if store.progress[ask.id] != nil || ask.status == .running || ask.status == .pending {
            Text("Working on it…").font(.system(size: 12, weight: .semibold)).foregroundColor(t.sub)
        } else if ask.status == .failed {
            Text("Stopped: tap to try again").font(.system(size: 12, weight: .semibold)).foregroundColor(t.accent)
        }
    }
}

struct AskDetailView: View {
    let id: UUID
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var router: Router
    @Environment(\.theme) private var t
    @Environment(\.dismiss) private var dismiss
    @State private var confirmDelete = false

    var body: some View {
        Group {
            if let a = store.ask(id) {
                content(a)
            } else {
                EmptyState(icon: AnyView(GlyphView(glyph: .sparkle)), title: "Not here", text: "This occasion was deleted.")
            }
        }
        .screen()
        .navigationTitle(store.ask(id)?.venue?.found == true ? (store.ask(id)?.venue?.name ?? "") : "Occasion")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Menu {
                    Button(role: .destructive) { confirmDelete = true } label: { Label("Delete this occasion", systemImage: "trash") }
                } label: { Image(systemName: "ellipsis.circle") }
            }
        }
        .confirmationDialog("Delete this occasion and its photos?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                dismiss()
                store.deleteAsk(id)
            }
        }
    }

    private func content(_ a: AskSession) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header(a).id("top")
                    if a.result == nil, store.progress[a.id] != nil || a.status == .running || a.status == .pending {
                        AskProgressCard(ask: a, progress: store.progress[a.id], runsOn: store.runsOn.contains(a.id))
                    }
                    if a.status == .failed, a.result == nil {
                        ErrorCard(text: a.error.isEmpty ? "Something went wrong." : a.error) { store.retryAsk(a.id) }
                    }
                    if let v = a.venue, v.found || !v.ambience.isEmpty || !a.photos.isEmpty {
                        VenueCard(ask: a, venue: v).id("venue")
                    }
                    if let w = a.weather { ConditionsCard(weather: w) }
                    if let r = a.result { result(r, a) }
                    if a.result != nil {
                        FollowUps(turns: a.thread, progress: store.progress[a.id], error: store.errors[a.id],
                                  placeholder: "Make it more casual?", retry: { store.retryAsk(a.id) },
                                  send: { store.askFollowUp(a.id, $0) }) { turn in
                            ForEach(Array(turn.looks.enumerated()), id: \.element.id) { _, l in
                                LookCard(look: l, label: "New look", ask: a)
                            }
                        }
                        .id("followup")
                    }
                    UsageLine(usage: a.usage, model: a.model)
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

    private func header(_ a: AskSession) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Kicker(text: Clock.format(a.when, "EEEE d MMMM · h:mm a"))
            Text(a.occasion).font(Fonts.display(28)).foregroundColor(t.text).fixedSize(horizontal: false, vertical: true)
            let parts = a.activity.components(separatedBy: ",").map { $0.trimmed }.filter { !$0.isEmpty }
            if !parts.isEmpty {
                Flow(spacing: 6) { ForEach(parts, id: \.self) { Tag(text: $0) } }
            }
        }
        .padding(.top, 6)
    }

    @ViewBuilder
    private func result(_ r: AskResult, _ a: AskSession) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Kicker(text: "The read")
            RefText(text: r.read, font: Fonts.display(18, .regular))
            if !r.dressCode.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "tshirt").font(.system(size: 13, weight: .semibold)).foregroundColor(t.accent)
                    Text(r.dressCode).font(.system(size: 15, weight: .semibold)).foregroundColor(t.text)
                }
            }
            if !r.palette.isEmpty {
                Text("Colours for tonight").font(.system(size: 13, weight: .semibold)).foregroundColor(t.sub).padding(.top, 4)
                SwatchRow(colors: r.palette, size: 40)
            }
        }
        .glass(16)
        .id("read")
        if r.looks.isEmpty {
            Text("No complete look could be made from the wardrobe yet: see what's worth buying below.")
                .font(.system(size: 14)).foregroundColor(t.sub).glass(16)
        }
        ForEach(Array(r.looks.enumerated()), id: \.element.id) { i, l in
            LookCard(look: l, label: i == 0 ? "Look 1 · the pick" : "Look \(i + 1)", ask: a).id("look\(i + 1)")
        }
        if !r.activityNote.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Kicker(text: "For what you'll be doing")
                RefText(text: r.activityNote)
            }
            .glass(16)
        }
        if !r.avoid.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Kicker(text: "Leave these at home")
                Bullets(items: r.avoid, icon: "xmark", iconSize: 10)
            }
            .glass(16)
            .id("avoid")
        }
        if !r.buy.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Kicker(text: "Worth buying")
                ForEach(Array(r.buy.enumerated()), id: \.offset) { _, b in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(b.item.capitalizedFirst).font(.system(size: 15, weight: .semibold)).foregroundColor(t.text)
                        RefText(text: b.why, font: .system(size: 14), color: t.sub)
                    }
                }
            }
            .glass(16)
            .id("buy")
        }
    }
}

/// The steps of an occasion while they run.
struct AskProgressCard: View {
    @Environment(\.theme) private var t
    let ask: AskSession
    let progress: Progress?
    let runsOn: Bool

    private let steps: [(AskStage, String)] = [
        (.research, "Finding the place"), (.photos, "Looking at photos of it"),
        (.weather, "Checking the weather and the light"), (.styling, "Putting your looks together"),
    ]

    private func order(_ s: AskStage) -> Int {
        switch s {
        case .research: return 0
        case .photos: return 1
        case .weather: return 2
        case .styling: return 3
        case .done: return 4
        }
    }

    var body: some View {
        let current = order(progress?.stage ?? ask.stage)
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Kicker(text: "Your stylist is on it")
                Spacer()
                if let s = progress?.started {
                    TimelineView(.periodic(from: s, by: 1)) { ctx in
                        Text("\(max(0, Int(ctx.date.timeIntervalSince(s)))) s").font(.system(size: 12, weight: .semibold).monospacedDigit()).foregroundColor(t.faint)
                    }
                }
            }
            ForEach(Array(steps.enumerated()), id: \.offset) { i, s in
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 10) {
                        ZStack {
                            if i < current {
                                Image(systemName: "checkmark.circle.fill").foregroundColor(t.accent)
                            } else if i == current, progress != nil {
                                ProgressView().scaleEffect(0.7).tint(t.accent)
                            } else {
                                Circle().strokeBorder(t.faint, lineWidth: 1.5).frame(width: 14, height: 14)
                            }
                        }
                        .frame(width: 20)
                        Text(s.1).font(.system(size: 14, weight: i == current ? .semibold : .regular))
                            .foregroundColor(i <= current ? t.text : t.faint)
                    }
                    if s.0 == .research {
                        let qs = progress?.searches.isEmpty == false ? progress!.searches : ask.searches
                        ForEach(Array(qs.prefix(4).enumerated()), id: \.offset) { _, q in
                            HStack(spacing: 6) {
                                Image(systemName: "magnifyingglass").font(.system(size: 10, weight: .semibold))
                                Text(q).font(.system(size: 12)).lineLimit(1)
                            }
                            .foregroundColor(t.faint)
                            .padding(.leading, 30)
                        }
                    }
                }
            }
            if let p = progress, !(p.title.isEmpty && p.notes.isEmpty) { LiveNotes(progress: p).padding(.top, 2) }
            Text("Usually one to two minutes. \(BackgroundTime.leaving(runsOn))").font(.system(size: 12)).foregroundColor(t.faint)
                .fixedSize(horizontal: false, vertical: true)
        }
        .glass(16)
    }
}

struct VenueCard: View {
    @Environment(\.theme) private var t
    let ask: AskSession
    let venue: VenueBrief

    var body: some View {
        let used = Set(ask.result?.photosUsed ?? [])
        VStack(alignment: .leading, spacing: 0) {
            if !ask.photos.isEmpty {
                TabView {
                    ForEach(ask.photos) { p in
                        ZStack(alignment: .bottomLeading) {
                            StoredImage(path: p.file, maxEdge: 1200, fill: true)
                                .frame(maxWidth: .infinity)
                                .frame(height: 240)
                                .clipped()
                            LinearGradient(colors: [.black.opacity(0), .black.opacity(0.6)], startPoint: .center, endPoint: .bottom)
                            HStack(spacing: 6) {
                                if !p.label.isEmpty { Text(p.label).font(.system(size: 11, weight: .bold, design: .rounded)) }
                                Text(p.host).font(.system(size: 12, weight: .medium)).lineLimit(1)
                                Spacer()
                                if used.contains(p.label) { Tag(text: "Used", icon: "checkmark", filled: true) }
                            }
                            .foregroundColor(.white)
                            .padding(.horizontal, 14)
                            .padding(.bottom, 26)
                        }
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .automatic))
                .frame(height: 240)
            }
            VStack(alignment: .leading, spacing: 10) {
                Kicker(text: venue.found ? (venue.kind.isEmpty ? "The venue" : venue.kind) : "The setting")
                if venue.found {
                    Text(venue.title).font(Fonts.display(23)).foregroundColor(t.text).fixedSize(horizontal: false, vertical: true)
                    if !venue.address.isEmpty {
                        Label(venue.address, systemImage: "mappin.and.ellipse").font(.system(size: 13)).foregroundColor(t.sub)
                    }
                }
                if !venue.ambience.isEmpty {
                    Text(venue.ambience).font(.system(size: 15)).foregroundColor(t.text).fixedSize(horizontal: false, vertical: true)
                }
                let chips: [(String, String)] = [("lightbulb", venue.lighting), ("sofa", venue.seating), ("music.note", venue.music),
                                                 ("building.2", venue.setting), ("tshirt", venue.dressCode), ("person.2", venue.crowd)]
                    .filter { !$0.1.trimmed.isEmpty }
                if !chips.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(Array(chips.enumerated()), id: \.offset) { _, c in
                            HStack(alignment: .firstTextBaseline, spacing: 10) {
                                Image(systemName: c.0).font(.system(size: 12, weight: .semibold)).foregroundColor(t.accent).frame(width: 18)
                                Text(c.1.capitalizedFirst).font(.system(size: 14)).foregroundColor(t.sub).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
                if !venue.interiorColors.isEmpty {
                    Text("Colours of the room: " + venue.interiorColors.joined(separator: ", "))
                        .font(.system(size: 13)).foregroundColor(t.faint)
                }
                if !venue.hours.isEmpty {
                    HStack(spacing: 8) {
                        Image(systemName: "clock").font(.system(size: 12, weight: .semibold)).foregroundColor(t.accent)
                        Text(venue.hours).font(.system(size: 13)).foregroundColor(t.sub).lineLimit(2)
                        Spacer(minLength: 4)
                        if venue.openAtTime == "yes" { Tag(text: "Open then", icon: "checkmark") }
                        if venue.openAtTime == "no" { Tag(text: "May be closed", icon: "exclamationmark.triangle", color: t.accent) }
                    }
                }
                if !venue.hoursNote.isEmpty { Text(venue.hoursNote).font(.system(size: 13)).foregroundColor(t.faint) }
                if !venue.notes.isEmpty { Bullets(items: venue.notes) }
                if !venue.sources.isEmpty {
                    Flow(spacing: 8) {
                        ForEach(Array(venue.sources.prefix(4).enumerated()), id: \.offset) { _, s in
                            if let u = URL(string: s.url) {
                                Link(destination: u) {
                                    Label(s.host.isEmpty ? "Source" : s.host, systemImage: "link")
                                        .font(.system(size: 12, weight: .medium)).foregroundColor(t.sub)
                                        .padding(.horizontal, 10).padding(.vertical, 6)
                                        .background(Capsule().fill(t.text.opacity(0.07)))
                                }
                            }
                        }
                    }
                }
                if !venue.otherBranches.isEmpty {
                    Text("Other branches: " + venue.otherBranches.joined(separator: ", ")).font(.system(size: 12)).foregroundColor(t.faint)
                }
            }
            .padding(16)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .clipShape(RoundedRectangle(cornerRadius: Corner.card, style: .continuous))
        .modifier(CardSurface())
    }
}

struct ConditionsCard: View {
    @Environment(\.theme) private var t
    let weather: WeatherNote

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: weather.symbol)
                .symbolRenderingMode(.multicolor)
                .font(.system(size: 30))
                .frame(width: 44)
            VStack(alignment: .leading, spacing: 3) {
                Text("\(weather.temp) · \(weather.condition)").font(Fonts.display(19)).foregroundColor(t.text)
                Text([weather.lightLine, weather.rainChance >= 10 ? "\(weather.rainChance)% rain" : "", "humidity \(weather.humidity)%"]
                        .filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.system(size: 13)).foregroundColor(t.sub).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 3) {
                Text(weather.place).font(.system(size: 13, weight: .semibold)).foregroundColor(t.text).lineLimit(1)
                Text(Clock.time(weather.time, zone: weather.timeZone)).font(.system(size: 12)).foregroundColor(t.faint)
            }
        }
        .glass(16)
    }
}

/// One suggested look: the board, the pieces and how to wear them, and why.
struct LookCard: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var router: Router
    @Environment(\.theme) private var t
    let look: Look
    let label: String
    let ask: AskSession

    var body: some View {
        let worn = ask.wornLook == look.id
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Kicker(text: label)
                    Text(look.title).font(Fonts.display(25)).foregroundColor(t.text).fixedSize(horizontal: false, vertical: true)
                    if !look.vibe.isEmpty {
                        Text(look.vibe).font(.system(size: 15).italic()).foregroundColor(t.sub).fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 8)
                if worn { Tag(text: "Worn", icon: "checkmark", filled: true) }
            }
            LookBoard(codes: look.codes)
            VStack(alignment: .leading, spacing: 12) {
                ForEach(Array(look.items.enumerated()), id: \.offset) { _, li in
                    Button {
                        if let i = store.item(code: li.code) { router.push(.item(i.id)) }
                    } label: {
                        HStack(alignment: .top, spacing: 12) {
                            ItemThumb(code: li.code, size: 44, label: false)
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(store.item(code: li.code)?.displayName ?? li.code).font(.system(size: 15, weight: .semibold)).foregroundColor(t.text)
                                        .lineLimit(1)
                                    Text(li.code).font(.system(size: 11, weight: .bold, design: .rounded)).foregroundColor(t.faint)
                                }
                                if !li.how.isEmpty {
                                    Text(li.how.capitalizedFirst).font(.system(size: 13)).foregroundColor(t.sub)
                                        .fixedSize(horizontal: false, vertical: true).multilineTextAlignment(.leading)
                                }
                            }
                            Spacer(minLength: 0)
                        }
                    }
                    .buttonStyle(Pressable())
                }
            }
            if !look.why.isEmpty { RefText(text: look.why) }
            if !look.colorStory.isEmpty {
                HStack(alignment: .top, spacing: 10) {
                    HStack(spacing: -5) {
                        ForEach(Array(look.codes.compactMap { store.item(code: $0)?.colors.first }.prefix(4).enumerated()), id: \.offset) { _, c in
                            Circle().fill(Color(hex: c.hex)).frame(width: 16, height: 16)
                                .overlay(Circle().strokeBorder(t.bg, lineWidth: 1.5))
                        }
                    }
                    .padding(.top, 2)
                    RefText(text: look.colorStory, font: .system(size: 14), color: t.sub)
                }
            }
            if !look.styling.isEmpty { Bullets(items: look.styling, icon: "sparkle", iconSize: 10) }
            if !look.grooming.isEmpty {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Image(systemName: "comb").font(.system(size: 12, weight: .semibold)).foregroundColor(t.accent).frame(width: 12)
                    RefText(text: look.grooming, font: .system(size: 14), color: t.sub)
                }
            }
            if !look.fitCheck.isEmpty {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Image(systemName: "checkmark.seal").font(.system(size: 12, weight: .semibold)).foregroundColor(t.accent).frame(width: 12)
                    RefText(text: "Before you leave: " + look.fitCheck, font: .system(size: 14), color: t.sub)
                }
            }
            HStack(spacing: 10) {
                SecondaryButton(title: worn ? "Worn" : "Wear this", icon: worn ? "checkmark" : "calendar.badge.plus") {
                    guard !worn else { return }
                    Haptic.success()
                    store.wore(look.codes)
                    store.updateAsk(ask.id) { $0.wornLook = look.id }
                    store.say("Marked as worn today")
                }
                PrimaryButton(title: "Check me", icon: "camera.fill") {
                    router.checkLook(look, from: ask)
                }
            }
            .padding(.top, 2)
        }
        .glass(16)
    }
}
