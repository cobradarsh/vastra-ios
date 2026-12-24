import Foundation
import SwiftUI
import UIKit

struct Toast: Identifiable, Equatable {
    var id = UUID()
    var text: String
    var icon = "checkmark.circle.fill"
}

/// What a request in flight is doing, for the screen.
struct Progress: Equatable {
    var started = Date()
    var stage: AskStage = .styling
    /// What the stylist is working on, as a short line (the 5.6 models)...
    var title = ""
    /// ...or its notes as it thinks (summarised), newest at the end (the others).
    var notes = ""
    var searches: [String] = []
    /// How much of the answer has arrived (characters).
    var written = 0
}

/// Everything the app knows, kept in one JSON file and a folder of pictures in the app's own container.
@MainActor
final class Store: ObservableObject {
    static let shared = Store()

    @Published var data = AppData() { didSet { unsaved = true } }
    @Published var toast: Toast?
    @Published var hasKey = false
    @Published var themeID: String = Pref.d.string(forKey: Pref.theme) ?? Palette.defaultID {
        didSet { Pref.d.set(themeID, forKey: Pref.theme) }
    }
    /// Requests in flight, by the id of the occasion, mirror check or "tag".
    @Published var progress: [UUID: Progress] = [:] {
        // The screen stays on while the stylist works: a phone that locks itself would cut the answer off.
        didSet { if progress.isEmpty != oldValue.isEmpty { UIApplication.shared.isIdleTimerDisabled = !progress.isEmpty } }
    }
    /// Pieces being catalogued by the stylist right now.
    @Published var tagging: Set<UUID> = []
    /// Pieces whose pictures are being prepared (cut-out, thumbnail).
    @Published var preparing: Set<UUID> = []
    @Published var errors: [UUID: String] = [:]
    /// The occasions and checks whose work iOS has agreed to let run on after the app is left (iPhone 18 build).
    @Published var runsOn: Set<UUID> = []
    /// Cataloguing: one request at a time; pieces it failed on wait for "Read again" or the next launch.
    var tagRunning = false
    var tagFailed: Set<UUID> = []

    let images = ImageStore(root: Paths.support)
    /// Demo data for the test hooks: shown, never written to disk.
    private(set) var demo = false
    /// Test hooks: other addresses for the API, the image search and the weather (a stand-in server).
    var apiBase: String?
    var searchBase: String?
    var weatherBase: String?
    /// Test hook: a key for the stand-in API, kept in memory only and used only with the demo data.
    private(set) var testKey: String?
    /// Test hook: lets requests made with the demo data use the saved key. Off unless asked for, because every
    /// such request spends the owner's API credit.
    var demoLive = false
    private var saveWork: DispatchWorkItem?
    /// Something changed since the file was last written.
    private var unsaved = false
    /// Where the file is written: a wardrobe with its answers takes a while to encode, too long for the screen to wait.
    private static let saver = DispatchQueue(label: "vastra.save", qos: .userInitiated)
    /// The work on each occasion or mirror check, and the cataloguing, so they can be stopped from the Lock Screen.
    var work: [UUID: Task<Void, Never>] = [:]
    var tagWork: Task<Void, Never>?
    /// The pieces being added, and the time for it. One for all: ten photos taken one after the other are one job.
    private var adding: [UUID] = []
    private var addTime: BackgroundTime?

    var palette: Palette { Palette.named(themeID) }

    init() {
        Pref.register()
        themeID = Pref.d.string(forKey: Pref.theme) ?? Palette.defaultID
        load()
        hasKey = !(Secrets.get(Keychain.claudeKey) ?? "").isEmpty
    }

    // MARK: Saving

    private func load() {
        let url = Paths.stateFile
        guard let raw = try? Data(contentsOf: url) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let d = try? decoder.decode(AppData.self, from: raw) {
            data = d
            unsaved = false
            // Work that was cut off when the app last closed is marked so it can be tried again.
            for i in data.asks.indices where data.asks[i].status == .running || data.asks[i].status == .pending {
                data.asks[i].status = .failed
                data.asks[i].error = "Stopped when the app closed. Tap Try again."
            }
            for i in data.checks.indices where data.checks[i].status == .running || data.checks[i].status == .pending {
                data.checks[i].status = .failed
                data.checks[i].error = "Stopped when the app closed. Tap Try again."
            }
        } else {
            // Never overwrite a file that could not be read: keep it beside the new one.
            let keep = Paths.support.appendingPathComponent("vastra.before-\(Int(Date().timeIntervalSince1970)).json")
            try? FileManager.default.moveItem(at: url, to: keep)
        }
    }

    func save() {
        guard !demo else { return }
        saveWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.writeFile(wait: false) }
        saveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: work)
    }

    /// Writes what is not saved yet, and returns once it is on disk (the app is about to leave the screen).
    func saveNow() { writeFile(wait: true) }

    private func writeFile(wait: Bool) {
        guard !demo else { return }
        saveWork?.cancel()
        saveWork = nil
        guard unsaved else {
            // A write may still be on its way.
            if wait { Self.saver.sync {} }
            return
        }
        unsaved = false
        let copy = data
        let job: () -> Void = {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            encoder.dateEncodingStrategy = .iso8601
            guard let raw = try? encoder.encode(copy) else { return }
            try? raw.write(to: Paths.stateFile, options: [.atomic])
        }
        if wait { Self.saver.sync(execute: job) } else { Self.saver.async(execute: job) }
    }

    /// Test hook: show sample data without touching the saved file or the owner's pictures.
    func showDemo(_ d: AppData) {
        saveNow()
        demo = true
        images.root = Paths.demo
        images.clearCache()
        data = d
        progress = [:]
        errors = [:]
        tagging = []
        preparing = []
    }

    func say(_ text: String, icon: String = "checkmark.circle.fill") {
        toast = Toast(text: text, icon: icon)
    }

    // MARK: The key

    func setKey(_ pasted: String) -> Bool {
        guard let key = ClaudeKey.clean(pasted) else { return false }
        Secrets.set(key, for: Keychain.claudeKey)
        hasKey = true
        return true
    }

    func removeKey() {
        Secrets.set(nil, for: Keychain.claudeKey)
        hasKey = false
    }

    func setTestKey(_ v: String) { testKey = v.isEmpty ? nil : v }

    /// The key for a request: the stand-in key in tests, else the saved one (in the demo only when allowed).
    var requestKey: String? {
        if let t = testKey { return t }
        if demo && !demoLive { return nil }
        let k = Secrets.get(Keychain.claudeKey) ?? ""
        return k.isEmpty ? nil : k
    }

    var model: String { Pref.d.string(forKey: Pref.model) ?? ClaudeModel.default }

    var client: ClaudeClient? {
        guard let key = requestKey else { return nil }
        var c = ClaudeConfig(key: key)
        c.workspace = Pref.d.string(forKey: Pref.workspace) ?? ""
        c.model = model
        c.city = data.profile.city
        if let b = apiBase { c.base = b }
        ClaudeClient.useKeyHeader = Pref.d.bool(forKey: Pref.keyHeader)
        return ClaudeClient(config: c)
    }

    func checkKey() async -> String {
        guard let c = client else { return "No key saved." }
        let r = await c.check()
        Pref.d.set(ClaudeClient.useKeyHeader, forKey: Pref.keyHeader)
        switch r {
        case let .success(m): return m
        case let .failure(e): return e.localizedDescription
        }
    }

    var weather: Weather {
        var w = Weather()
        if let b = weatherBase { w.geoBase = b; w.base = b }
        return w
    }

    var photoFinder: VenuePhotoFinder {
        var f = VenuePhotoFinder()
        if let b = searchBase { f.base = b }
        return f
    }

    // MARK: Spend

    func record(_ reply: ClaudeReply, task: String) {
        // The way the key was accepted (Authorization or x-api-key) is kept for the next request.
        Pref.d.set(ClaudeClient.useKeyHeader, forKey: Pref.keyHeader)
        data.spend.append(Spend(date: Date(), task: task, model: reply.model, cost: reply.cost))
        if data.spend.count > 2000 { data.spend.removeFirst(data.spend.count - 2000) }
    }

    var spentThisMonth: Double {
        let cal = Calendar.current
        let now = Date()
        return data.spend.filter { cal.isDate($0.date, equalTo: now, toGranularity: .month) }.reduce(0) { $0 + $1.cost }
    }

    // MARK: Wardrobe

    func item(_ id: UUID) -> WardrobeItem? { data.items.first { $0.id == id } }
    func item(code: String) -> WardrobeItem? { data.item(code: code) }

    func updateItem(_ id: UUID, _ change: (inout WardrobeItem) -> Void) {
        guard let i = data.items.firstIndex(where: { $0.id == id }) else { return }
        change(&data.items[i])
        save()
    }

    func items(in c: Category) -> [WardrobeItem] { Catalog.sorted(data.items.filter { $0.category == c }) }

    static func photoFile(_ id: UUID) -> String { "items/\(id.uuidString).jpg" }
    static func cutFile(_ id: UUID) -> String { "items/\(id.uuidString)-cut.png" }
    static func cardFile(_ id: UUID) -> String { "items/\(id.uuidString)-t.jpg" }

    /// The picture to show for a piece: its cut-out when there is one, else its photo.
    func display(_ item: WardrobeItem) -> String {
        item.hasCutout ? Self.cutFile(item.id) : Self.photoFile(item.id)
    }

    /// Adds pieces from photos (or ready cut-outs), then has them catalogued. The work goes on when the app is left.
    func addItems(_ photos: [PhotoSource], cutouts: [CGImage] = [], category: Category) {
        guard !photos.isEmpty || !cutouts.isEmpty else { return }
        var added: [(UUID, PhotoSource?, CGImage?)] = []
        for p in photos {
            var item = WardrobeItem(code: data.nextCode(for: category), category: category)
            item.added = Date()
            data.items.append(item)
            added.append((item.id, p, nil))
        }
        for c in cutouts {
            var item = WardrobeItem(code: data.nextCode(for: category), category: category)
            item.added = Date()
            data.items.append(item)
            added.append((item.id, nil, c))
        }
        save()
        Haptic.success()
        for (id, _, _) in added { preparing.insert(id) }
        adding += added.map { $0.0 }
        let pieces = added
        let n = pieces.count
        if addTime == nil {
            let time = BackgroundTime("vastra.add", shown: .init(title: "Adding to your wardrobe", subtitle: "Preparing the pictures",
                                                                 expected: 12 + 3 * Double(n))) { [weak self] in self?.tagWork?.cancel() }
            addTime = time
            Task { await followAdding(time) }
        }
        Task {
            let started = Date()
            // Several at a time: each takes a second or two, most of it on one core.
            let lanes = Machine.roomy ? 4 : 2
            await withTaskGroup(of: Void.self) { group in
                for lane in 0..<min(lanes, n) {
                    group.addTask { @MainActor in
                        for i in stride(from: lane, to: n, by: lanes) {
                            await self.prepare(pieces[i].0, photo: pieces[i].1, cut: pieces[i].2)
                        }
                    }
                }
            }
            Diag.log("prepared \(n) in \(Int(Date().timeIntervalSince(started) * 1000)) ms, cut out \(pieces.filter { item($0.0)?.hasCutout == true }.count)")
        }
    }

    /// Follows the pieces being added to the end: their pictures, then the stylist's catalogue.
    private func followAdding(_ time: BackgroundTime) async {
        while !time.stopped {
            let all = Double(max(1, adding.count))
            let left = adding.filter { preparing.contains($0) }.count
            let read = adding.filter { item($0)?.tagged == true }.count
            time.reached((0.4 * (all - Double(left)) + 0.6 * Double(read)) / all)
            if left == 0 {
                // Does nothing while a request is on its way, and when nothing (more) can be read.
                tagPending()
                guard tagRunning else { break }
                time.say("Your stylist is reading them")
            }
            try? await Task.sleep(nanoseconds: 300_000_000)
        }
        adding = []
        addTime = nil
        finish(time, ok: !time.stopped)
    }

    /// Hands back the time for some work. Away from the screen the answer goes to disk first: iOS may freeze the app at
    /// once, and later end it without a word.
    func finish(_ time: BackgroundTime?, ok: Bool = true) {
        if UIApplication.shared.applicationState != .active { saveNow() }
        time?.end(ok: ok)
    }

    /// Ends the work on an occasion or a mirror check (stopped on the Lock Screen while the app was away).
    func stop(_ id: UUID) { work[id]?.cancel() }

    /// Makes a piece's pictures: the photo (long edge 1600), its cut-out where possible, and the card the stylist sees.
    func prepare(_ id: UUID, photo: PhotoSource?, cut: CGImage?) async {
        let root = images.root
        let result = await Task.detached(priority: .userInitiated) { () -> (photo: Data?, cut: Data?, card: Data?, colors: [NamedColor]) in
            var photoJPEG: Data?
            var cutImage: CGImage? = cut
            var base: CGImage?
            if let p = photo, let big = p.upright(maxEdge: 1600) {
                base = big
                photoJPEG = ImageOps.jpeg(big, quality: 0.85)
                if cutImage == nil { cutImage = Imaging.cutout(big) }
            } else if let c = cut {
                photoJPEG = ImageOps.jpeg(ImageOps.flattened(c, padding: 0.06) ?? c, quality: 0.85)
            }
            var cutPNG: Data?
            var card: CGImage?
            if let c = cutImage {
                let trimmed = ImageOps.opaqueBounds(c).flatMap { ImageOps.crop(c, $0) } ?? c
                let small = ImageOps.scaled(trimmed, maxEdge: 1200) ?? trimmed
                cutPNG = ImageOps.png(small)
                card = ImageOps.flattened(ImageOps.scaled(trimmed, maxEdge: 420) ?? trimmed, padding: 0.07)
            } else if let b = base {
                card = ImageOps.scaled(Imaging.subject(b), maxEdge: 448)
            }
            let colors = (cutImage ?? card).map { ImageOps.colors($0, count: 3) } ?? []
            return (photoJPEG, cutPNG, card.flatMap { ImageOps.jpeg($0, quality: 0.85) }, colors)
        }.value
        guard images.root == root else { return }
        if let p = result.photo { images.write(p, Self.photoFile(id)) }
        if let c = result.cut { images.write(c, Self.cutFile(id)) }
        if let t = result.card { images.write(t, Self.cardFile(id)) }
        updateItem(id) { item in
            item.hasCutout = result.cut != nil
            if item.colors.isEmpty { item.colors = result.colors }
        }
        preparing.remove(id)
    }

    func deleteItem(_ id: UUID) {
        data.items.removeAll { $0.id == id }
        for f in [Self.photoFile(id), Self.cutFile(id), Self.cardFile(id)] { images.remove(f) }
        save()
    }

    /// The owner wore these pieces today.
    func wore(_ codes: [String]) {
        let now = Date()
        for c in codes {
            guard let i = data.items.firstIndex(where: { $0.code.uppercased() == c.uppercased() }) else { continue }
            if let last = data.items[i].lastWorn, Calendar.current.isDate(last, inSameDayAs: now) { continue }
            data.items[i].worn += 1
            data.items[i].lastWorn = now
        }
        save()
    }

    // MARK: Asks and checks

    func ask(_ id: UUID) -> AskSession? { data.asks.first { $0.id == id } }
    func check(_ id: UUID) -> MirrorCheck? { data.checks.first { $0.id == id } }

    func updateAsk(_ id: UUID, _ change: (inout AskSession) -> Void) {
        guard let i = data.asks.firstIndex(where: { $0.id == id }) else { return }
        change(&data.asks[i])
        save()
    }

    func updateCheck(_ id: UUID, _ change: (inout MirrorCheck) -> Void) {
        guard let i = data.checks.firstIndex(where: { $0.id == id }) else { return }
        change(&data.checks[i])
        save()
    }

    func deleteAsk(_ id: UUID) {
        guard let a = ask(id) else { return }
        data.asks.removeAll { $0.id == id }
        try? FileManager.default.removeItem(at: images.url(a.folder))
        save()
    }

    func deleteCheck(_ id: UUID) {
        guard let c = check(id) else { return }
        data.checks.removeAll { $0.id == id }
        images.remove(c.photoFile)
        images.remove(c.faceFile)
        save()
    }

    var sortedAsks: [AskSession] { data.asks.sorted { $0.created > $1.created } }
    var sortedChecks: [MirrorCheck] { data.checks.sorted { $0.date > $1.date } }

    // MARK: Profile

    func updateProfile(_ change: (inout StyleProfile) -> Void) {
        change(&data.profile)
        data.profile.updated = Date()
        save()
    }

    static let referenceFile = "profile/reference.jpg"

    func setReference(_ photo: Data) async {
        let jpeg = await Task.detached { ImageOps.prepared(photo, maxEdge: 1400, quality: 0.85) }.value
        guard let j = jpeg else { return }
        images.write(j, Self.referenceFile)
        updateProfile { $0.hasReference = true }
    }

    func removeReference() {
        images.remove(Self.referenceFile)
        updateProfile { $0.hasReference = false }
    }
}
