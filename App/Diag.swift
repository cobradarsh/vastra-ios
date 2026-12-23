import Foundation
import os
import SwiftUI
import UIKit

/// Test hooks, off unless Library/Caches/vs-diag exists in the app's container when the app starts.
/// vastra://_diag/<command>?<args> (or lines in Library/Caches/vs-diag-cmd); results in Library/Caches/vs-diag.log.
/// Where that folder is out of reach (a phone without a jailbreak), a developer launch with VASTRA_DIAG=1 turns them
/// on too: the hooks are then given in VASTRA_DIAG_STEPS ("demo?tab=mirror|wait?s=2|open?kind=check"), and the log
/// also goes to the app's output and the system log.
/// `demo` shows invented sample data without touching what is saved; nothing here logs the owner's own
/// pictures, notes or key (counts and kinds only).
enum Diag {
    static var enabled = false
    private static let logURL = Paths.caches.appendingPathComponent("vs-diag.log")
    private static let cmdURL = Paths.caches.appendingPathComponent("vs-diag-cmd")
    private static let q = DispatchQueue(label: "vs.diag")
    private static var aloud = false
    private static let system = Logger(subsystem: "com.cobradarsh.vastra", category: "diag")
    private static var timer: Timer?
    /// Demo checks and occasions as they were before `progress` showed them working (put back by `on=0`).
    @MainActor private static var savedChecks: [UUID: MirrorCheck] = [:]
    @MainActor private static var savedAsks: [UUID: AskSession] = [:]

    static func setup() {
        let env = ProcessInfo.processInfo.environment
        aloud = env["VASTRA_DIAG"] == "1"
        enabled = aloud || FileManager.default.fileExists(atPath: Paths.caches.appendingPathComponent("vs-diag").path)
        guard enabled else { return }
        // The output may be a pipe whose reader has gone.
        if aloud { signal(SIGPIPE, SIG_IGN) }
        log("launch \(Bundle.main.version) (\(Bundle.main.build)) ios=\(UIDevice.current.systemVersion) home=\(NSHomeDirectory())")
        // How the app's life goes, to tell a crash from being closed: memory warnings, the end, crash signals.
        let nc = NotificationCenter.default
        _ = nc.addObserver(forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: .main) { _ in
            log("memory warning footprint=\(footprintMB()) MB")
        }
        _ = nc.addObserver(forName: UIApplication.willTerminateNotification, object: nil, queue: .main) { _ in log("will terminate") }
        installCrashLog()
        // Command file: the app takes the file (deletes it) and runs each line, so the sender can see it was read.
        DispatchQueue.main.async {
            timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { _ in
                guard let s = try? String(contentsOf: cmdURL, encoding: .utf8) else { return }
                try? FileManager.default.removeItem(at: cmdURL)
                for line in s.split(separator: "\n").map({ String($0).trimmed }) where !line.isEmpty {
                    if let u = URL(string: "vastra://_diag/" + line) { Task { @MainActor in handle(u) } }
                }
            }
        }
        if aloud, let steps = env["VASTRA_DIAG_STEPS"] { Task { @MainActor in await run(steps) } }
    }

    /// Hooks handed over at launch, one after the other; "wait?s=2" waits.
    @MainActor
    private static func run(_ steps: String) async {
        try? await Task.sleep(nanoseconds: 1_500_000_000)
        for s in steps.split(separator: "|").map({ String($0).trimmed }) where !s.isEmpty {
            guard let u = URL(string: "vastra://_diag/" + s) else { log("not a step: \(s)"); continue }
            if u.path == "/wait" {
                let given = URLComponents(url: u, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "s" }?.value
                try? await Task.sleep(nanoseconds: UInt64((Double(given ?? "") ?? 1) * 1_000_000_000))
            } else {
                handle(u)
            }
        }
        log("steps done")
    }

    @MainActor
    private static var appState: String {
        switch UIApplication.shared.applicationState {
        case .active: return "active"
        case .inactive: return "inactive"
        default: return "background"
        }
    }

    /// The app's memory footprint (what the system's memory limit counts), in MB.
    static func footprintMB() -> Int {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let kr = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) }
        }
        return kr == KERN_SUCCESS ? Int(info.phys_footprint / 1_048_576) : -1
    }

    // A crash signal writes one line to the log (with nothing but `write`, the one thing safe to do there) and
    // then ends the app as it would have.
    private static var crashFD: Int32 = -1
    private static var crashLine: UnsafeMutablePointer<UInt8>?
    private static var crashLength = 0

    private static func installCrashLog() {
        let text = Array("---------------------- CRASH signal 00\n".utf8)
        crashFD = open(logURL.path, O_WRONLY | O_APPEND | O_CREAT, 0o644)
        guard crashFD >= 0 else { return }
        let line = UnsafeMutablePointer<UInt8>.allocate(capacity: text.count)
        line.initialize(from: text, count: text.count)
        crashLine = line
        crashLength = text.count
        for sig in [SIGABRT, SIGSEGV, SIGBUS, SIGILL, SIGTRAP, SIGFPE] {
            signal(sig) { s in
                if let b = Diag.crashLine, Diag.crashFD >= 0 {
                    b[Diag.crashLength - 3] = UInt8(48 + (s / 10) % 10)
                    b[Diag.crashLength - 2] = UInt8(48 + s % 10)
                    _ = write(Diag.crashFD, b, Diag.crashLength)
                }
                signal(s, SIG_DFL)
                raise(s)
            }
        }
    }

    static func log(_ s: String) {
        guard enabled else { return }
        let line = "\(ISO8601DateFormatter().string(from: Date())) \(s)\n"
        if aloud {
            fputs(line, stdout)
            fflush(stdout)
            system.notice("\(s, privacy: .public)")
        }
        q.async {
            if let h = try? FileHandle(forWritingTo: logURL) {
                h.seekToEndOfFile()
                h.write(line.data(using: .utf8)!)
                try? h.close()
            } else {
                try? line.data(using: .utf8)!.write(to: logURL)
            }
        }
    }

    @MainActor
    static func handle(_ url: URL) {
        guard enabled else { return }
        let c = URLComponents(url: url, resolvingAgainstBaseURL: false)
        let cmd = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        var a: [String: String] = [:]
        for i in c?.queryItems ?? [] { a[i.name] = i.value ?? "" }
        let store = Store.shared
        let router = Router.shared
        switch cmd {
        case "state":
            // Counts only: the owner's own notes and pictures stay out of the log.
            let d = store.data
            let byCat = Category.allCases.map { cat in "\(cat.prefix)\(d.items.filter { $0.category == cat }.count)" }.joined(separator: ",")
            log("state demo=\(store.demo) items=\(d.items.count) [\(byCat)] tagged=\(d.items.filter { $0.tagged }.count) cutouts=\(d.items.filter { $0.hasCutout }.count) checks=\(d.checks.count) done=\(d.checks.filter { $0.report != nil }.count) asks=\(d.asks.count) done=\(d.asks.filter { $0.result != nil }.count) looks=\(d.asks.map { $0.allLooks.count }) key=\(store.hasKey) model=\(store.model) theme=\(store.themeID) tab=\(router.tab.rawValue) paths=\(router.mirrorPath.count)/\(router.wardrobePath.count)/\(router.askPath.count) busy=\(store.progress.count) tagging=\(store.tagging.count) preparing=\(store.preparing.count) errors=\(store.errors.count) profile=\(d.profile.hasLooks) spend=\(String(format: "%.4f", store.spentThisMonth))")
        case "item":
            // One piece by position, without the owner's own note.
            let list = Catalog.sorted(store.data.items)
            let i = Int(a["index"] ?? "0") ?? 0
            guard list.indices.contains(i) else { log("item: none at \(i)"); return }
            let it = list[i]
            log("item \(it.code) tagged=\(it.tagged) cut=\(it.hasCutout) kind=\(it.kind) colors=\(it.colors.map { "\($0.name) \($0.hex)" }) pattern=\(it.pattern) fabric=\(it.fabric) fit=\(it.fit) formality=\(it.formality) warmth=\(it.warmth) files=\(store.images.exists(Store.photoFile(it.id)))/\(store.images.exists(Store.cutFile(it.id)))/\(store.images.exists(Store.cardFile(it.id)))")
        case "ask":
            let list = store.sortedAsks
            let i = Int(a["index"] ?? "0") ?? 0
            guard list.indices.contains(i) else { log("ask: none at \(i)"); return }
            let s = list[i]
            let r = s.result
            log("ask \(i) status=\(s.status.rawValue) stage=\(s.stage.rawValue) error=\(s.error) venue=\(s.venue?.found ?? false) name=\(store.demo ? s.venue?.title ?? "-" : "(not logged)") open=\(s.venue?.openAtTime ?? "-") photos=\(s.photos.count) labels=\(s.photos.map { $0.label }) weather=\(s.weather?.short ?? "-") light=\(s.weather?.light ?? "-") looks=\(r?.looks.count ?? 0) codes=\(r?.looks.map { $0.codes.joined(separator: "+") } ?? []) used=\(r?.photosUsed ?? []) palette=\(r?.palette.count ?? 0) avoid=\(r?.avoid.count ?? 0) buy=\(r?.buy.count ?? 0) thread=\(s.thread.count) searches=\(s.searches.count) cost=\(String(format: "%.4f", s.usage.cost)) calls=\(s.usage.calls) in=\(s.usage.input) cacheRead=\(s.usage.cacheRead) out=\(s.usage.output) model=\(s.model)")
            // The stylist's words about a real occasion stay out of the log; demo answers are made up.
            if let r = r, store.demo { log("ask read: \(String(r.read.prefix(160)))") }
        case "check":
            let list = store.sortedChecks
            let i = Int(a["index"] ?? "0") ?? 0
            guard list.indices.contains(i) else { log("check: none at \(i)"); return }
            let k = list[i]
            let r = k.report
            log("check \(i) status=\(k.status.rawValue) error=\(k.error) face=\(k.hasFace) photo=\(store.images.exists(k.photoFile)) score=\(r?.score ?? -1) tweaks=\(r?.tweaks.count ?? 0) swaps=\(r?.swaps.map { $0.code } ?? []) working=\(r?.working.count ?? 0) best=\(r?.bestColors.count ?? 0) weather=\(k.weather?.short ?? "-") thread=\(k.thread.count) cost=\(String(format: "%.4f", k.usage.cost)) in=\(k.usage.input) cacheRead=\(k.usage.cacheRead) out=\(k.usage.output) model=\(k.model)")
            if let r = r, store.demo { log("check headline: \(r.headline)") }
        case "keystate":
            let key = store.testKey ?? Secrets.get(Keychain.claudeKey) ?? ""
            log("key test=\(store.testKey != nil) kind=\(key.isEmpty ? "none" : ClaudeKey.kind(key)) length=\(key.count) header=\(Pref.d.bool(forKey: Pref.keyHeader))")
        case "secretcheck":
            // Both places a key can be kept, tried with a made-up value under another name (the real key is not touched).
            let account = "diag-check"
            Keychain.set("probe-1", for: account)
            let keychain = Keychain.get(account) == "probe-1"
            Keychain.set(nil, for: account)
            let stored = Secrets.set("probe-2", for: account)
            let back = Secrets.get(account) == "probe-2"
            let place = Secrets.place(account)
            Secrets.set(nil, for: account)
            log("secretcheck keychain=\(keychain) stored=\(stored) readback=\(back) place=\(place) cleared=\(Secrets.place(account) == "none") key=\(Secrets.place(Keychain.claudeKey))")
        case "checkkey":
            Task { log("checkkey: " + (await store.checkKey())) }
        case "demo":
            let started = Date()
            let d = Demo.data()
            store.showDemo(d)
            router.mirrorPath = []
            router.wardrobePath = []
            router.askPath = []
            router.mePath = []
            router.pendingLook = nil
            router.tab = MainTab(rawValue: a["tab"] ?? "mirror") ?? .mirror
            log("demo on items=\(d.items.count) checks=\(d.checks.count) asks=\(d.asks.count) in \(Int(Date().timeIntervalSince(started) * 1000)) ms")
        case "tab":
            router.tab = MainTab(rawValue: a["name"] ?? "mirror") ?? .mirror
            log("tab \(router.tab.rawValue)")
        case "category":
            router.category = Category(rawValue: a["name"] ?? "upper") ?? .upper
            log("category \(router.category.rawValue)")
        case "open":
            // Opens a check, an occasion or a piece by its position in its list (never by name). `zoom=1`: the way a tap
            // on its picture does.
            let i = Int(a["index"] ?? "0") ?? 0
            let zoom = a["zoom"] == "1"
            switch a["kind"] ?? "ask" {
            case "check":
                let list = store.sortedChecks
                guard list.indices.contains(i) else { log("open: no check at \(i)"); return }
                router.show(.check(list[i].id, zoom: zoom))
            case "item":
                let list = Catalog.sorted(store.data.items)
                guard list.indices.contains(i) else { log("open: no item at \(i)"); return }
                router.show(.item(list[i].id, zoom: zoom))
            default:
                let list = store.sortedAsks
                guard list.indices.contains(i) else { log("open: no ask at \(i)"); return }
                router.show(.ask(list[i].id))
            }
            log("open \(a["kind"] ?? "ask") \(i)")
        case "back":
            router.mirrorPath = []
            router.wardrobePath = []
            router.askPath = []
            router.mePath = []
            log("back")
        case "scroll":
            let to = a["to"] ?? "top"
            router.scroll(to: to)
            log("scroll \(to)")
        case "sheet":
            router.showAdd = a["show"] != "0"
            log("sheet \(router.showAdd)")
        case "theme":
            let id = a["id"] ?? Palette.defaultID
            if Palette.all.contains(where: { $0.id == id }) { store.themeID = id }
            log("theme \(store.themeID)")
        case "pending":
            // "Check me in this" for a look of the occasion at a position (the mirror screen shows it).
            let list = store.sortedAsks
            let i = Int(a["index"] ?? "0") ?? 0
            let n = Int(a["look"] ?? "0") ?? 0
            if a["on"] == "0" { router.pendingLook = nil; log("pending off"); return }
            guard list.indices.contains(i), list[i].allLooks.indices.contains(n) else { log("pending: no look"); return }
            router.checkLook(list[i].allLooks[n], from: list[i])
            log("pending \(i)/\(n)")
        case "progress":
            // Shows the working state of an occasion or a check (demo data only), for pictures of the screens.
            guard store.demo else { log("progress: demo data is needed"); return }
            let i = Int(a["index"] ?? "0") ?? 0
            let on = a["on"] != "0"
            if a["kind"] == "check" {
                let list = store.sortedChecks
                guard list.indices.contains(i) else { return }
                let id = list[i].id
                if on {
                    if savedChecks[id] == nil { savedChecks[id] = list[i] }
                    store.updateCheck(id) { $0.status = .running; $0.report = nil }
                    store.progress[id] = Progress(started: Date().addingTimeInterval(-14), stage: .styling,
                                                  notes: Demo.thinking, searches: [], written: 0)
                } else {
                    store.progress[id] = nil
                    if let saved = savedChecks.removeValue(forKey: id) { store.updateCheck(id) { $0 = saved } }
                }
            } else {
                let list = store.sortedAsks
                guard list.indices.contains(i) else { return }
                let id = list[i].id
                let stage = AskStage(rawValue: a["stage"] ?? "photos") ?? .photos
                if on {
                    if savedAsks[id] == nil { savedAsks[id] = list[i] }
                    store.updateAsk(id) { $0.status = .running; $0.stage = stage; $0.result = nil }
                    store.progress[id] = Progress(started: Date().addingTimeInterval(-23), stage: stage,
                                                  notes: stage == .styling ? Demo.thinking : "",
                                                  searches: ["The Copper Hop Indiranagar", "The Copper Hop Indiranagar ambience dress code"], written: 0)
                } else {
                    store.progress[id] = nil
                    if let saved = savedAsks.removeValue(forKey: id) { store.updateAsk(id) { $0 = saved } }
                }
            }
            log("progress \(a["kind"] ?? "ask") \(i) \(on)")
        case "addsample":
            // Adds drawn sample pieces through the same path as photos (demo data only).
            guard store.demo else { log("addsample: demo data is needed"); return }
            let cat = Category(rawValue: a["category"] ?? "upper") ?? .upper
            let n = max(1, min(6, Int(a["n"] ?? "1") ?? 1))
            let photos = (0..<n).compactMap { k in Demo.samplePhoto(cat, k) }
            let cut = a["cut"] == "1"
            if cut {
                store.addItems([], cutouts: (0..<n).compactMap { k in Demo.sampleCut(cat, k) }, category: cat)
            } else {
                store.addItems(photos.map { .file($0) }, category: cat)
            }
            log("addsample \(cat.rawValue) \(n) cut=\(cut)")
        case "tag":
            // Catalogues untagged pieces now (demo: only with a stand-in key or `live`).
            if a["all"] == "1" { for it in store.data.items { store.updateItem(it.id) { $0.tagged = false } } }
            store.tagFailed = []
            store.tagPending(force: true)
            log("tag started untagged=\(store.data.items.filter { !$0.tagged }.count)")
        case "runask":
            guard store.demo else { log("runask: demo data is needed"); return }
            let text = a["text"] ?? "A date at The Copper Hop, Indiranagar"
            let when = Catalog.guessWhen(text) ?? Date().addingTimeInterval(86_400)
            let id = store.startAsk(occasion: text, activity: a["activity"] ?? "Dinner", when: when, own: [])
            router.show(.ask(id))
            log("runask started when=\(Clock.long(when))")
        case "runcheck":
            guard store.demo else { log("runcheck: demo data is needed"); return }
            guard let photo = Demo.mirrorPhoto(Demo.outfitA) else { log("runcheck: no photo"); return }
            let id = store.startCheck(photo: .file(photo), occasion: a["occasion"] ?? "Dinner with friends")
            router.show(.check(id))
            log("runcheck started")
        case "followup":
            guard store.demo else { log("followup: demo data is needed"); return }
            let i = Int(a["index"] ?? "0") ?? 0
            let text = a["text"] ?? "Something a little more casual?"
            if a["kind"] == "check" {
                let list = store.sortedChecks
                guard list.indices.contains(i) else { return }
                store.checkFollowUp(list[i].id, text)
            } else {
                let list = store.sortedAsks
                guard list.indices.contains(i) else { return }
                store.askFollowUp(list[i].id, text)
            }
            log("followup \(a["kind"] ?? "ask") \(i)")
        case "stop":
            // Ends a request the way the Lock Screen's stop button does.
            let i = Int(a["index"] ?? "0") ?? 0
            let ids = a["kind"] == "check" ? store.sortedChecks.map { $0.id } : store.sortedAsks.map { $0.id }
            guard ids.indices.contains(i) else { log("stop: none at \(i)"); return }
            log("stop \(a["kind"] ?? "ask") \(i) running=\(store.work[ids[i]] != nil)")
            store.stop(ids[i])
        case "weather":
            // The forecast lookup on its own (the city named here, nothing of the owner's).
            let city = a["city"] ?? "Bengaluru"
            let when = Date().addingTimeInterval(Double(Int(a["hours"] ?? "3") ?? 3) * 3600)
            Task {
                let w = await store.weather.note(city: city, at: when)
                log("weather \(city): \(w.map { "\($0.place) \($0.short) light=\($0.light) zone=\($0.zone)" } ?? "none")")
            }
        case "photos":
            // The venue picture search on its own (the query and venue named here, nothing of the owner's).
            let query = a["q"] ?? "The Copper Hop Indiranagar interior"
            let name = a["name"] ?? "The Copper Hop"
            Task {
                let f = store.photoFinder
                let found = await f.venueHits(query, name: name)
                let got = await f.fetch(found.named, limit: Int(a["limit"] ?? "4") ?? 4)
                log("photos hits=\(found.found) named=\(found.named.count) fetched=\(got.count) sizes=\(got.map { ImageOps.size($0.jpeg).map { "\($0.w)x\($0.h)" } ?? "?" }) hosts=\(got.compactMap { URL(string: $0.hit.page)?.host }) titles=\(found.named.prefix(4).map { String($0.title.prefix(40)) })")
            }
        case "estimate":
            let n = store.data.items.count
            log("estimate items=\(n) ask=\(Estimate.dollars(Estimate.ask(items: n, model: store.model))) mirror=\(Estimate.dollars(Estimate.mirror(items: n, model: store.model))) tag=\(Estimate.dollars(Estimate.tagging(items: 1, model: store.model)))")
        case "live":
            // Demo requests may use the saved key (real cost) only after this has been switched on.
            store.demoLive = a["on"] == "1"
            log("live \(store.demoLive)")
        case "setkey":
            store.setTestKey(a["value"] ?? "")
            log("setkey test=\(store.testKey != nil)")
        case "base":
            store.apiBase = (a["url"] ?? "").isEmpty ? nil : a["url"]
            log("base \(store.apiBase ?? "default")")
        case "searchbase":
            store.searchBase = (a["url"] ?? "").isEmpty ? nil : a["url"]
            log("searchbase \(store.searchBase ?? "default")")
        case "weatherbase":
            store.weatherBase = (a["url"] ?? "").isEmpty ? nil : a["url"]
            log("weatherbase \(store.weatherBase ?? "default")")
        case "model":
            if let m = a["id"], ClaudeModel.all.contains(where: { $0.id == m }) { Pref.d.set(m, forKey: Pref.model) }
            log("model \(store.model)")
        case "toast":
            store.say(a["text"] ?? "Saved")
            log("toast")
        case "dismiss":
            router.showAdd = false
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap { $0.windows }
                .first { $0.isKeyWindow }?.rootViewController?.dismiss(animated: false)
            log("dismiss")
        case "work":
            // Work without a request (nothing is sent to Claude, nothing costs): does iOS let the app carry on after it
            // is left, and is the network still there at the end (a weather lookup, which is free)?
            let seconds = max(5, Int(a["seconds"] ?? "90") ?? 90)
            let started = Date()
            Task {
                let time = BackgroundTime("vastra.work", shown: .init(title: "Your stylist is on it", subtitle: "A test, no request", expected: Double(seconds)))
                while Date().timeIntervalSince(started) < Double(seconds), !time.stopped {
                    log("work \(Int(Date().timeIntervalSince(started))) of \(seconds) s, app \(appState)")
                    try? await Task.sleep(nanoseconds: 5_000_000_000)
                }
                let w = await store.weather.note(city: "Bengaluru", at: Date().addingTimeInterval(3 * 3600))
                log("work done after \(Int(Date().timeIntervalSince(started))) s, app \(appState), stopped=\(time.stopped) network=\(w != nil)")
                time.end(ok: !time.stopped)
            }
            log("work started, \(seconds) s")
        case "frames":
            // How many screen updates the app keeps up with in the next seconds, and the longest gap between two.
            let seconds = Double(a["s"] ?? "3") ?? 3
            FrameCount().run(seconds) { log("frames \($0)") }
            log("frames counting for \(seconds) s, screen \(UIScreen.main.maximumFramesPerSecond) Hz")
        case "machine":
            log("machine cores=\(ProcessInfo.processInfo.activeProcessorCount) memory=\(ProcessInfo.processInfo.physicalMemory / 1_048_576) MB roomy=\(Machine.roomy) screen=\(Int(UIScreen.main.nativeBounds.width))x\(Int(UIScreen.main.nativeBounds.height)) @\(Int(UIScreen.main.scale))x footprint=\(footprintMB()) MB")
        case "snapshot":
            snapshot(a["name"] ?? "snap")
        default:
            log("unknown command \(cmd)")
        }
    }

    /// A picture of the app's windows, for checking the layout on the real screen.
    @MainActor
    static func snapshot(_ name: String) {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let windows = scenes.flatMap { $0.windows }.filter { !$0.isHidden }.sorted { $0.windowLevel.rawValue < $1.windowLevel.rawValue }
        guard let key = windows.first(where: { $0.isKeyWindow }) ?? windows.first else { log("snapshot: no window"); return }
        let format = UIGraphicsImageRendererFormat.default()
        format.opaque = true
        var drew = false
        let img = UIGraphicsImageRenderer(bounds: key.bounds, format: format).image { ctx in
            UIColor.black.setFill()
            ctx.fill(key.bounds)
            for w in windows { drew = w.drawHierarchy(in: w.frame, afterScreenUpdates: true) || drew }
        }
        let u = Paths.caches.appendingPathComponent("vs-snap-\(name).png")
        try? img.pngData()?.write(to: u)
        log("snapshot \(u.lastPathComponent) \(Int(key.bounds.width))x\(Int(key.bounds.height)) drew=\(drew)")
    }
}

/// Counts the screen updates the app gets to answer (the "frames" hook).
private final class FrameCount: NSObject {
    private var link: CADisplayLink?
    private var first = 0.0, last = 0.0, longest = 0.0
    private var count = 0, late = 0

    func run(_ seconds: Double, done: @escaping (String) -> Void) {
        let l = CADisplayLink(target: self, selector: #selector(tick(_:)))
        l.preferredFrameRateRange = CAFrameRateRange(minimum: 80, maximum: 120, preferred: 120)
        l.add(to: .main, forMode: .common)
        link = l
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [self] in
            l.invalidate()
            link = nil
            let took = max(last - first, 0.001)
            done("\(count) in \(String(format: "%.1f", took)) s = \(Int((Double(count) / took).rounded())) a second, longest gap \(String(format: "%.1f", longest * 1000)) ms, late \(late)")
        }
    }

    @objc private func tick(_ l: CADisplayLink) {
        if last > 0 {
            let gap = l.timestamp - last
            count += 1
            longest = max(longest, gap)
            // More than one update of a 120 Hz screen missed.
            if gap > 0.021 { late += 1 }
        } else {
            first = l.timestamp
        }
        last = l.timestamp
    }
}
