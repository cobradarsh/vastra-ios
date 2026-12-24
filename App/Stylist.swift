import Foundation
import UIKit

/// The requests: cataloguing pieces, a mirror check, an occasion (research, photos, weather, styling) and the
/// follow-up questions after each.
extension Store {
    /// The API's content blocks for a message: text as it is, pictures read from their files (or given in `files`).
    func content(_ blocks: [SentBlock], cacheLast: Bool, files: [String: Data] = [:]) async -> [[String: Any]] {
        await Self.encode(blocks, cacheLast: cacheLast, files: files, root: images.root)
    }

    /// Off the main thread: a wardrobe's pictures come to several megabytes.
    nonisolated private static func encode(_ blocks: [SentBlock], cacheLast: Bool, files: [String: Data], root: URL) async -> [[String: Any]] {
        var out: [[String: Any]] = []
        for b in blocks {
            if !b.file.isEmpty {
                guard let d = files[b.file] ?? (try? Data(contentsOf: root.appendingPathComponent(b.file))) else { continue }
                out.append(["type": "image",
                            "source": ["type": "base64", "media_type": "image/jpeg", "data": d.base64EncodedString()] as [String: Any]])
            } else if !b.text.isEmpty {
                out.append(["type": "text", "text": b.text])
            }
        }
        if cacheLast, !out.isEmpty { out[out.count - 1]["cache_control"] = ["type": "ephemeral"] }
        return out
    }

    /// Each piece's card picture (the one the stylist sees), by code.
    func cards() -> [String: String] {
        var out: [String: String] = [:]
        for i in data.items where images.exists(Self.cardFile(i.id)) { out[i.code] = Self.cardFile(i.id) }
        return out
    }

    var referenceFile: String? {
        data.profile.hasReference && images.exists(Self.referenceFile) ? Self.referenceFile : nil
    }

    private func message(_ error: Error) -> String {
        if Task.isCancelled { return "Stopped before it was finished. Tap Try again." }
        return (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
    }

    /// Puts what a stream sends on the screen.
    private func notes(_ id: UUID) -> (StreamEvent) -> Void {
        let gather = StreamGather { [weak self] got in
            MainActor.assumeIsolated {
                guard let self = self, var p = self.progress[id] else { return }
                if !got.title.isEmpty, got.title != p.title {
                    p.title = got.title
                    Diag.log("title chars=\(got.title.count) after \(Int(Date().timeIntervalSince(p.started))) s")
                }
                p.notes += got.notes
                if p.notes.count > 1600 { p.notes = String(p.notes.suffix(1200)) }
                p.written += got.written
                p.searches += got.searches
                self.progress[id] = p
            }
        }
        return { gather.take($0) }
    }

    /// Runs the work on an occasion or a mirror check, kept by its id so that it can be stopped.
    private func start(_ id: UUID, _ job: @escaping @MainActor () async -> Void) {
        work[id] = Task { @MainActor in
            await job()
            self.work[id] = nil
        }
    }

    /// Time for a request the owner has just started, on past the moment they leave the app.
    private func time(_ name: String, for id: UUID, _ title: String, _ subtitle: String, seconds: Double) -> BackgroundTime {
        BackgroundTime(name, shown: .init(title: title, subtitle: subtitle, expected: seconds), runsOn: { [weak self] on in
            if on { self?.runsOn.insert(id) } else { self?.runsOn.remove(id) }
        }, stop: { [weak self] in self?.stop(id) })
    }

    private func askTime(_ id: UUID) -> BackgroundTime {
        time("vastra.ask", for: id, "Your stylist is on it", "Starting", seconds: 110)
    }

    private func checkTime(_ id: UUID) -> BackgroundTime {
        time("vastra.check", for: id, "Mirror check", "Reading your photo", seconds: 55)
    }

    // MARK: Cataloguing

    func tagPending(force: Bool = false) {
        guard client != nil, !tagRunning else { return }
        if force { tagFailed = [] }
        let pending = data.items.filter {
            !$0.tagged && !preparing.contains($0.id) && !tagFailed.contains($0.id) && images.exists(Self.cardFile($0.id))
        }
        guard !pending.isEmpty else { return }
        let batch = Array(pending.prefix(6))
        tagRunning = true
        for i in batch { tagging.insert(i.id) }
        tagWork = Task {
            let ok = await runTagging(batch.map { $0.id })
            for i in batch { tagging.remove(i.id) }
            tagRunning = false
            if ok { tagPending() }
        }
    }

    /// Catalogues up to six pieces in one request. False when it failed (the pieces are then left for later).
    func runTagging(_ ids: [UUID]) async -> Bool {
        guard let c = client else { return false }
        let task = BackgroundTime("vastra.tag")
        defer { finish(task) }
        let pieces = ids.compactMap { item($0) }
        // A larger picture than the card, made fresh: the cut-out on grey, or the photo.
        var files: [String: Data] = [:]
        var list: [(index: Int, category: Category, file: String)] = []
        for (n, piece) in pieces.enumerated() {
            let cut = piece.hasCutout ? images.data(Self.cutFile(piece.id)) : nil
            let photo = images.data(Self.photoFile(piece.id))
            let jpeg: Data? = await Task.detached(priority: .utility) { () -> Data? in
                if let d = cut, let cg = ImageOps.upright(d, maxEdge: 720), let flat = ImageOps.flattened(cg, padding: 0.06) {
                    return ImageOps.jpeg(flat, quality: 0.85)
                }
                if let d = photo { return ImageOps.prepared(d, maxEdge: 768, quality: 0.85) }
                return nil
            }.value
            guard let j = jpeg else { continue }
            let key = "tag:\(piece.id.uuidString)"
            files[key] = j
            list.append((n + 1, piece.category, key))
        }
        guard !list.isEmpty else { return false }
        let sent = await content(Prompts.tagging(list), cacheLast: false, files: files)
        let req = ClaudeAsk(system: Prompts.system, messages: [["role": "user", "content": sent]],
                            effort: "low", schema: Prompts.tagSchema, maxTokens: 8000)
        do {
            let reply = try await c.send(req)
            record(reply, task: "Cataloguing")
            let tags = Answers.tags(reply.text)
            for t in tags {
                guard let piece = pieces[safe: t.index - 1] else { continue }
                updateItem(piece.id) { i in
                    if i.name.trimmed.isEmpty { i.name = t.name.capitalizedFirst }
                    if !t.kind.isEmpty { i.kind = t.kind }
                    if !t.colors.isEmpty { i.colors = t.colors }
                    if !t.pattern.isEmpty { i.pattern = t.pattern }
                    if !t.fabric.isEmpty { i.fabric = t.fabric }
                    if !t.fit.isEmpty { i.fit = t.fit }
                    if t.formality > 0 { i.formality = t.formality }
                    if t.warmth > 0 { i.warmth = t.warmth }
                    if !t.season.isEmpty { i.season = t.season }
                    if !t.notes.isEmpty { i.notes = t.notes }
                    i.tagged = true
                }
            }
            let done = Set(tags.compactMap { pieces[safe: $0.index - 1]?.id })
            for id in ids where !done.contains(id) { tagFailed.insert(id) }
            Diag.log("tagging asked=\(ids.count) got=\(tags.count) cost=\(String(format: "%.4f", reply.cost))")
            return !done.isEmpty
        } catch {
            for id in ids { tagFailed.insert(id) }
            errors[Self.tagErrorID] = message(error)
            Diag.log("tagging failed: \(message(error))")
            return false
        }
    }

    static let tagErrorID = UUID(uuidString: "00000000-0000-0000-0000-00000000007A")!

    // MARK: Occasions

    @discardableResult
    func startAsk(occasion: String, activity: String, when: Date, own: [Data]) -> UUID {
        var a = AskSession()
        a.occasion = occasion.trimmed
        a.activity = activity.trimmed
        a.when = when
        a.status = .pending
        data.asks.append(a)
        save()
        let id = a.id
        let folder = a.folder
        // From the tap on, not only once the photos are ready: the phone may be locked straight away.
        let time = client == nil ? nil : askTime(id)
        start(id) { [self] in
            var n = 0
            for d in own {
                let jpeg = await Task.detached(priority: .userInitiated) { ImageOps.prepared(d, maxEdge: 1024, quality: 0.82) }.value
                guard let j = jpeg else { continue }
                n += 1
                let file = "\(folder)/own\(n).jpg"
                images.write(j, file)
                updateAsk(id) { $0.photos.append(VenuePhoto(label: "", file: file, mine: true)) }
            }
            await runAsk(id, time)
        }
        return id
    }

    func retryAsk(_ id: UUID) {
        guard let a = ask(id), progress[id] == nil else { return }
        if a.status == .failed, a.result != nil, a.thread.last?.mine == true {
            start(id) { [self] in await runAskFollowUp(id) }
        } else {
            start(id) { [self] in await runAsk(id) }
        }
    }

    func runAsk(_ id: UUID, _ given: BackgroundTime? = nil) async {
        var task = given
        defer { finish(task, ok: ask(id)?.status == .done) }
        guard progress[id] == nil, let first = ask(id) else { return }
        errors[id] = nil
        guard let c = client else {
            updateAsk(id) { $0.status = .failed; $0.error = ClaudeError.noKey.localizedDescription }
            return
        }
        if task == nil { task = askTime(id) }
        progress[id] = Progress(started: Date(), stage: first.stage)
        updateAsk(id) { $0.status = .running; $0.error = ""; $0.model = c.config.model }
        defer { progress[id] = nil }
        do {
            if ask(id)?.stage == .research {
                progress[id]?.stage = .research
                task?.say("Finding the place")
                guard let a = ask(id) else { return }
                let text = Prompts.research(occasion: a.occasion, activity: a.activity, when: a.when, city: data.profile.city)
                let reply = try await c.send(ClaudeAsk(system: Prompts.system, messages: [["role": "user", "content": text]],
                                                       effort: "medium", schema: Prompts.venueSchema, search: true,
                                                       maxSearches: 5, maxTokens: 16000))
                record(reply, task: "Venue research")
                var brief = Answers.venue(reply.text) ?? VenueBrief()
                if brief.city.trimmed.isEmpty { brief.city = data.profile.city }
                updateAsk(id) {
                    $0.venue = brief
                    $0.searches = reply.queries
                    $0.usage.add(reply)
                    $0.stage = .photos
                }
                progress[id]?.searches = reply.queries
                Diag.log("ask research found=\(brief.found) searches=\(reply.queries.count) cost=\(String(format: "%.4f", reply.cost))")
            }
            if ask(id)?.stage == .photos {
                progress[id]?.stage = .photos
                task?.say("Looking at photos of it")
                if let a = ask(id), let v = a.venue, v.found, !v.imageQuery.trimmed.isEmpty {
                    let finder = photoFinder
                    let found = await finder.venueHits(v.imageQuery, name: v.name.trimmed.isEmpty ? v.imageQuery : v.name)
                    let got = await finder.fetch(found.named, limit: 6)
                    try Task.checkCancellation()
                    var photos: [VenuePhoto] = []
                    for (n, g) in got.enumerated() {
                        let file = "\(a.folder)/v\(n + 1).jpg"
                        images.write(g.jpeg, file)
                        photos.append(VenuePhoto(label: "", file: file, page: g.hit.page, title: g.hit.title))
                    }
                    updateAsk(id) { $0.photos = photos + $0.photos.filter { $0.mine } }
                    Diag.log("ask photos hits=\(found.found) named=\(found.named.count) kept=\(photos.count)")
                }
                updateAsk(id) { $0.stage = .weather }
            }
            if ask(id)?.stage == .weather {
                progress[id]?.stage = .weather
                task?.say("Checking the weather and the light")
                if let a = ask(id) {
                    let city = (a.venue?.city.nilIfEmpty ?? data.profile.city).trimmed
                    if !city.isEmpty, let w = await weather.note(city: city, at: a.when) {
                        updateAsk(id) { $0.weather = w }
                    }
                    try Task.checkCancellation()
                    Diag.log("ask weather city=\(city.isEmpty ? "-" : "set") got=\(ask(id)?.weather != nil)")
                }
                updateAsk(id) { $0.stage = .styling }
            }
            if ask(id)?.stage == .styling {
                progress[id]?.stage = .styling
                task?.say("Putting your looks together")
                guard var a = ask(id) else { return }
                // Labels: the web's photos first (V1...), then the owner's own.
                var n = 0
                a.photos = a.photos.filter { !$0.mine } + a.photos.filter { $0.mine }
                for i in a.photos.indices {
                    n += 1
                    a.photos[i].label = "V\(n)"
                }
                let labelled = a.photos
                updateAsk(id) { $0.photos = labelled }
                let blocks = Prompts.styling(
                    occasion: a.occasion, activity: a.activity, when: a.when, weather: a.weather, venue: a.venue,
                    photos: labelled.map { (Prompts.VenuePhotoLabel(label: $0.label, host: $0.host, title: $0.title, mine: $0.mine), $0.file) },
                    query: a.venue?.imageQuery ?? "", profile: data.profile, reference: referenceFile,
                    items: data.items, thumbs: cards())
                let sent = await content(blocks, cacheLast: true)
                let req = ClaudeAsk(system: Prompts.system, messages: [["role": "user", "content": sent]],
                                    effort: "high", schema: Prompts.askSchema, maxTokens: 32000)
                let reply = try await c.stream(req, onEvent: notes(id))
                record(reply, task: "Occasion styling")
                guard let r = Answers.ask(reply.text, items: data.items, photoLabels: labelled.map { $0.label }) else {
                    throw ClaudeError.badResponse("the looks could not be read")
                }
                updateAsk(id) {
                    $0.result = r
                    $0.raw = reply.text
                    $0.sent = blocks
                    $0.usage.add(reply)
                    $0.model = reply.model
                    $0.stage = .done
                    $0.status = .done
                }
                Haptic.success()
                Diag.log("ask done looks=\(r.looks.count) photosUsed=\(r.photosUsed.count) cost=\(String(format: "%.4f", reply.cost)) seconds=\(Int(reply.seconds))")
            }
            if ask(id)?.stage == .done, ask(id)?.status != .done { updateAsk(id) { $0.status = .done } }
        } catch {
            updateAsk(id) { $0.status = .failed; $0.error = message(error) }
            Haptic.warn()
            Diag.log("ask failed stage=\(ask(id)?.stage.rawValue ?? "-"): \(message(error))")
        }
    }

    func askFollowUp(_ id: UUID, _ text: String) {
        let t = text.trimmed
        guard !t.isEmpty, progress[id] == nil, ask(id)?.result != nil else { return }
        updateAsk(id) { $0.thread.append(ChatTurn(mine: true, text: t)) }
        start(id) { [self] in await runAskFollowUp(id) }
    }

    /// Earlier rounds that got an answer, as messages (a question left unanswered is left out).
    private func history(_ thread: [ChatTurn], question: (String) -> String) -> [[String: Any]] {
        var out: [[String: Any]] = []
        var i = 0
        while i < thread.count {
            let t = thread[i]
            if t.mine, i + 1 < thread.count, !thread[i + 1].mine, !thread[i + 1].failed {
                out.append(["role": "user", "content": question(t.text)])
                let a = thread[i + 1]
                out.append(["role": "assistant", "content": a.raw.isEmpty ? a.text : a.raw])
                i += 2
            } else {
                i += 1
            }
        }
        return out
    }

    func runAskFollowUp(_ id: UUID) async {
        guard progress[id] == nil, let a = ask(id), let last = a.thread.last, last.mine else { return }
        errors[id] = nil
        guard let c = client else { errors[id] = ClaudeError.noKey.localizedDescription; return }
        let task = time("vastra.followup", for: id, "Your stylist is on it", "Answering your question", seconds: 45)
        defer { finish(task, ok: errors[id] == nil) }
        progress[id] = Progress(started: Date(), stage: .styling)
        defer { progress[id] = nil }
        let sent = await content(a.sent, cacheLast: true)
        var messages: [[String: Any]] = [["role": "user", "content": sent], ["role": "assistant", "content": a.raw]]
        messages += history(Array(a.thread.dropLast()), question: Prompts.askFollowUp)
        messages.append(["role": "user", "content": Prompts.askFollowUp(last.text)])
        let req = ClaudeAsk(system: Prompts.system, messages: messages, effort: "medium", schema: Prompts.askSchema, maxTokens: 24000)
        do {
            let reply = try await c.stream(req, onEvent: notes(id))
            record(reply, task: "Occasion follow-up")
            let r = Answers.ask(reply.text, items: data.items, photoLabels: a.photos.map { $0.label })
            let text = r?.read.nilIfEmpty ?? (J.object(in: reply.text) == nil ? reply.text.trimmed : "Here you go.")
            updateAsk(id) {
                $0.thread.append(ChatTurn(mine: false, text: text, looks: r?.looks ?? [], raw: reply.text))
                $0.usage.add(reply)
                if $0.status == .failed { $0.status = .done; $0.error = "" }
            }
            Diag.log("ask followup looks=\(r?.looks.count ?? 0) cost=\(String(format: "%.4f", reply.cost))")
        } catch {
            errors[id] = message(error)
            Diag.log("ask followup failed: \(message(error))")
        }
    }

    // MARK: Mirror checks

    @discardableResult
    func startCheck(photo: PhotoSource, occasion: String, askID: UUID? = nil, look: Look? = nil) -> UUID {
        var c = MirrorCheck()
        c.occasion = occasion.trimmed
        c.askID = askID
        c.lookTitle = look?.title ?? ""
        c.plannedCodes = look?.codes ?? []
        c.status = .pending
        data.checks.append(c)
        save()
        let id = c.id
        let photoFile = c.photoFile, faceFile = c.faceFile
        progress[id] = Progress(started: Date(), stage: .research)
        let time = client == nil ? nil : checkTime(id)
        start(id) { [self] in
            let made = await Task.detached(priority: .userInitiated) { () -> (main: Data?, face: Data?, taken: Date?) in
                // In a full-length photo the face is a small part: with the memory for it, it is cut from all the
                // camera's pixels (24 megapixels, 5712 on the long edge).
                guard let big = photo.upright(maxEdge: Machine.roomy ? 5712 : 3024) else { return (nil, nil, nil) }
                let main = ImageOps.scaled(big, maxEdge: 2048).flatMap { ImageOps.jpeg($0, quality: 0.86) }
                let face = Imaging.face(in: big).flatMap { ImageOps.scaled($0, maxEdge: Machine.roomy ? 1024 : 768) }
                    .flatMap { ImageOps.jpeg($0, quality: 0.88) }
                return (main, face, photo.taken)
            }.value
            progress[id] = nil
            guard let main = made.main else {
                updateCheck(id) { $0.status = .failed; $0.error = "That photo could not be read. Try another one." }
                finish(time, ok: false)
                return
            }
            images.write(main, photoFile)
            if let f = made.face { images.write(f, faceFile) }
            updateCheck(id) { $0.hasFace = made.face != nil; $0.taken = made.taken }
            await runCheck(id, time)
        }
        return id
    }

    func retryCheck(_ id: UUID) {
        guard let c = check(id), progress[id] == nil else { return }
        if c.report != nil, c.thread.last?.mine == true {
            start(id) { [self] in await runCheckFollowUp(id) }
        } else {
            start(id) { [self] in await runCheck(id) }
        }
    }

    func runCheck(_ id: UUID, _ given: BackgroundTime? = nil) async {
        var task = given
        defer { finish(task, ok: check(id)?.status == .done) }
        guard progress[id] == nil, let first = check(id) else { return }
        errors[id] = nil
        guard images.exists(first.photoFile) else {
            updateCheck(id) { $0.status = .failed; $0.error = "The photo is missing. Take a new one." }
            return
        }
        guard let c = client else {
            updateCheck(id) { $0.status = .failed; $0.error = ClaudeError.noKey.localizedDescription }
            return
        }
        if task == nil { task = checkTime(id) }
        progress[id] = Progress(started: Date(), stage: .styling)
        defer { progress[id] = nil }
        updateCheck(id) { $0.status = .running; $0.error = ""; $0.model = c.config.model }
        do {
            var ctx = Prompts.MirrorContext()
            ctx.now = Date()
            ctx.taken = first.taken
            ctx.occasion = first.occasion
            ctx.lookTitle = first.lookTitle
            ctx.planned = first.plannedCodes
            ctx.hasFace = first.hasFace
            if let askID = first.askID, let a = ask(askID), ctx.occasion.isEmpty { ctx.occasion = a.occasion }
            if first.weather == nil, !data.profile.city.trimmed.isEmpty {
                progress[id]?.stage = .weather
                if let w = await weather.note(city: data.profile.city, at: ctx.now) { updateCheck(id) { $0.weather = w } }
                try Task.checkCancellation()
                progress[id]?.stage = .styling
            }
            ctx.weather = check(id)?.weather
            let blocks = Prompts.mirror(ctx, photo: first.photoFile, face: first.hasFace ? first.faceFile : nil,
                                        profile: data.profile, items: data.items, thumbs: cards())
            let sent = await content(blocks, cacheLast: true)
            let req = ClaudeAsk(system: Prompts.system, messages: [["role": "user", "content": sent]],
                                effort: "high", schema: Prompts.mirrorSchema, maxTokens: 32000)
            task?.say("Colours, fit and proportions")
            let reply = try await c.stream(req, onEvent: notes(id))
            record(reply, task: "Mirror check")
            guard let r = Answers.mirror(reply.text, items: data.items) else {
                throw ClaudeError.badResponse("the report could not be read")
            }
            updateCheck(id) {
                $0.report = r
                $0.raw = reply.text
                $0.sent = blocks
                $0.usage.add(reply)
                $0.model = reply.model
                $0.status = .done
            }
            if r.score > 0, Pref.d.bool(forKey: Pref.learn) {
                let learned = Answers.learn(data.profile, from: r, date: Date(), overwrite: false)
                if learned != data.profile { data.profile = learned; save() }
            }
            Haptic.success()
            Diag.log("check done score=\(r.score) tweaks=\(r.tweaks.count) swaps=\(r.swaps.count) cost=\(String(format: "%.4f", reply.cost)) seconds=\(Int(reply.seconds))")
        } catch {
            updateCheck(id) { $0.status = .failed; $0.error = message(error) }
            Haptic.warn()
            Diag.log("check failed: \(message(error))")
        }
    }

    func checkFollowUp(_ id: UUID, _ text: String) {
        let t = text.trimmed
        guard !t.isEmpty, progress[id] == nil, check(id)?.report != nil else { return }
        updateCheck(id) { $0.thread.append(ChatTurn(mine: true, text: t)) }
        start(id) { [self] in await runCheckFollowUp(id) }
    }

    func runCheckFollowUp(_ id: UUID) async {
        guard progress[id] == nil, let ch = check(id), let last = ch.thread.last, last.mine else { return }
        errors[id] = nil
        guard let c = client else { errors[id] = ClaudeError.noKey.localizedDescription; return }
        let task = time("vastra.followup", for: id, "Your stylist is on it", "Answering your question", seconds: 30)
        defer { finish(task, ok: errors[id] == nil) }
        progress[id] = Progress(started: Date(), stage: .styling)
        defer { progress[id] = nil }
        let sent = await content(ch.sent, cacheLast: true)
        var messages: [[String: Any]] = [["role": "user", "content": sent], ["role": "assistant", "content": ch.raw]]
        messages += history(Array(ch.thread.dropLast()), question: Prompts.mirrorFollowUp)
        messages.append(["role": "user", "content": Prompts.mirrorFollowUp(last.text)])
        let req = ClaudeAsk(system: Prompts.system, messages: messages, effort: "medium", schema: nil, maxTokens: 16000)
        do {
            let reply = try await c.stream(req, onEvent: notes(id))
            record(reply, task: "Mirror follow-up")
            updateCheck(id) {
                $0.thread.append(ChatTurn(mine: false, text: reply.text.trimmed, raw: reply.text))
                $0.usage.add(reply)
            }
            Diag.log("check followup chars=\(reply.text.count) cost=\(String(format: "%.4f", reply.cost))")
        } catch {
            errors[id] = message(error)
            Diag.log("check followup failed: \(message(error))")
        }
    }

    /// Fills the profile from a check's read, replacing what was there (the owner asked for it).
    func useRead(of id: UUID) {
        guard let r = check(id)?.report else { return }
        data.profile = Answers.learn(data.profile, from: r, date: check(id)?.date ?? Date(), overwrite: true)
        save()
        say("Profile updated from this check")
    }
}
