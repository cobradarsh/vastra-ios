import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// The owner's own Anthropic key, tidied. A paste often brings more than the key (quotes, "KEY=", a line break).
enum ClaudeKey {
    static func clean(_ pasted: String) -> String? {
        let joined = pasted.components(separatedBy: .whitespacesAndNewlines).joined()
        guard let r = joined.range(of: "sk-ant-[A-Za-z0-9_-]+", options: .regularExpression) else { return nil }
        let key = String(joined[r])
        return key.count >= 20 ? key : nil
    }

    /// What kind of credential it is, without showing any of it.
    static func kind(_ key: String) -> String {
        if key.hasPrefix("sk-ant-api") { return "Anthropic API key" }
        if key.hasPrefix("sk-ant-oat") { return "Claude subscription token (will not work here)" }
        if key.hasPrefix("sk-ant-admin") { return "Admin key (will not work here)" }
        if key.hasPrefix("sk-ant-") { return "Anthropic key" }
        return "not an Anthropic key"
    }
}

struct ClaudeModel: Equatable, Identifiable {
    var id: String
    var name: String
    var note: String
    /// US dollars per million tokens.
    var input: Double
    var output: Double
    var cacheRead: Double

    static let all = [
        ClaudeModel(id: "claude-opus-5-5", name: "Opus 5.5", note: "The sharpest eye. Recommended", input: 4, output: 20, cacheRead: 0.2),
        ClaudeModel(id: "claude-fable-5-2", name: "Fable 5.2", note: "Most capable, about twice the cost", input: 8, output: 40, cacheRead: 0.2),
        ClaudeModel(id: "claude-sonnet-5-5", name: "Sonnet 5.5", note: "Quicker, half the cost", input: 2, output: 10, cacheRead: 0.1),
        ClaudeModel(id: "claude-haiku-5-5", name: "Haiku 5.5", note: "Fastest and cheapest, plainer advice", input: 0.1, output: 0.5, cacheRead: 0.01),
    ]
    static let `default` = "claude-opus-5-5"

    static func named(_ id: String) -> ClaudeModel { all.first { $0.id == id } ?? all[0] }

    /// A rough cost in US dollars (cache writes at 1.25 times the input price, web searches at one cent each).
    static func cost(model: String, input: Int, output: Int, cacheRead: Int, cacheWrite: Int, searches: Int) -> Double {
        // A fallback model may have answered: price by the nearest known model.
        let m = all.first(where: { $0.id == model }) ?? all.first(where: { model.hasPrefix($0.id) }) ?? all[0]
        let perM = 1_000_000.0
        return Double(input) / perM * m.input + Double(output) / perM * m.output + Double(cacheRead) / perM * m.cacheRead
            + Double(cacheWrite) / perM * m.input * 1.25 + Double(searches) * 0.01
    }
}

struct ClaudeConfig {
    var key: String
    var workspace = ""
    var model = ClaudeModel.default
    var city = ""
    var country = "IN"
    var timeZone = TimeZone.current.identifier
    var base = "https://api.anthropic.com"
}

enum ClaudeError: Error, LocalizedError, Equatable {
    case noKey
    case http(Int, String)
    case refused
    case cutOff
    case badResponse(String)
    case network(String)

    var errorDescription: String? {
        switch self {
        case .noKey:
            return "Add your Claude API key in Me first."
        case let .http(code, message):
            let m = message.lowercased()
            if code == 401 || m.contains("invalid x-api-key") || m.contains("invalid bearer") || m.contains("authentication") {
                return "Anthropic did not accept the key. Check it in Me, or create a new one at platform.claude.com."
            }
            if m.contains("credit balance") { return "Your Anthropic account is out of credit. Add credit in the Claude Console under Billing." }
            if m.contains("not scoped to a workspace") {
                return "This key is not tied to one workspace. Enter the workspace ID in Me (Claude Console, Workspaces; it starts with wrkspc_)."
            }
            if code == 429 { return "Anthropic is rate-limiting this key right now. Try again in a minute." }
            if code == 529 || code >= 500 { return "Anthropic's servers are busy. Try again in a moment." }
            if code == 413 { return "The photos were too large to send. Try again with fewer pieces in the wardrobe." }
            return "Claude API error \(code): \(message)"
        case .refused:
            return "The stylist declined this one. Try a different photo or wording."
        case .cutOff:
            return "The answer was cut off before it finished. Try again."
        case let .badResponse(m):
            return "Unexpected answer from Claude: \(m)"
        case let .network(m):
            return "No connection: \(m)"
        }
    }
}

struct ClaudeReply {
    var text = ""
    var stop = ""
    var model = ""
    var input = 0
    var output = 0
    var cacheRead = 0
    var cacheWrite = 0
    var searches = 0
    var seconds = 0.0
    /// What the server-side web search looked for, in order.
    var queries: [String] = []
    var cost: Double {
        ClaudeModel.cost(model: model, input: input, output: output, cacheRead: cacheRead, cacheWrite: cacheWrite, searches: searches)
    }
}

/// Something to show while an answer is on its way.
enum StreamEvent: Equatable {
    /// A piece of the stylist's (summarised) thinking.
    case thinking(String)
    /// A piece of the answer itself.
    case text(String)
    /// A web search started, with what it looks for.
    case search(String)
}

/// Gathers a stream's pieces and hands them on a few times a second. Every screen that shows the stylist at work is
/// drawn again for each piece handed on; doing that for every word cost frames and battery for nothing anyone sees.
final class StreamGather: @unchecked Sendable {
    struct Pieces: Equatable {
        var notes = ""
        /// Characters of the answer.
        var written = 0
        var searches: [String] = []
    }

    private let lock = NSLock()
    private var held = Pieces()
    private var due = false
    private let every: Double
    private let queue: DispatchQueue
    private let hand: (Pieces) -> Void

    /// `hand` is called on `queue`, at most once every `every` seconds.
    init(every: Double = 0.15, queue: DispatchQueue = .main, hand: @escaping (Pieces) -> Void) {
        self.every = every
        self.queue = queue
        self.hand = hand
    }

    func take(_ ev: StreamEvent) {
        lock.lock()
        switch ev {
        case let .thinking(s): held.notes += s
        case let .text(s): held.written += s.count
        case let .search(q): held.searches.append(q)
        }
        let first = !due
        due = true
        lock.unlock()
        if first { queue.asyncAfter(deadline: .now() + every) { self.deliver() } }
    }

    private func deliver() {
        lock.lock()
        let pieces = held
        held = Pieces()
        due = false
        lock.unlock()
        hand(pieces)
    }
}

/// What one request asks for.
struct ClaudeAsk {
    var system: String
    var messages: [[String: Any]]
    var effort: String
    /// Ordered JSON schema for a structured answer, or nil for free text.
    var schema: JNode?
    var search = false
    var maxSearches = 5
    var maxTokens = 16000
}

/// Raw HTTP to the Messages API (there is no official Swift SDK). `send` waits for the whole answer (used with web
/// search, where the server may pause and hand the turn back); `stream` reads server-sent events and passes the
/// stylist's notes and the answer to the screen as they arrive.
struct ClaudeClient {
    var config: ClaudeConfig
    var session: URLSession = .shared
    /// Seconds to wait before a retry; the tests set it to nothing.
    var pause: (Int) -> Double = { attempt in Double(2 << attempt) }

    static let apiVersion = "2026-10-21"
    static let fallbackBeta = "server-side-fallback-2026-07-01"
    private static let schemaMark = "__VASTRA_SCHEMA__"

    /// How the key travels. The documented way is the Authorization header; x-api-key still works for older kinds
    /// of key. A key refused one way is tried the other way once, and the way that worked is remembered.
    static var useKeyHeader = false

    enum Search: Equatable { case dynamic, basic, none }

    /// The parts of a request that are dropped one at a time when the API says it cannot take them.
    struct Shape: Equatable {
        var fallbacks: Bool
        var format: Bool
        var search: Search
        var summaries = true

        /// The next thing to try after a 400 with this message, or nil when the message is about something else.
        func next(after message: String) -> Shape? {
            let m = message.lowercased()
            var s = self
            if fallbacks, m.contains("fallback") { s.fallbacks = false; return s }
            if summaries, m.contains("display") || m.contains("thinking") { s.summaries = false; return s }
            if format, m.contains("output_config") || m.contains("format") || m.contains("citation") || m.contains("schema") || m.contains("structured") || m.contains("grammar") {
                s.format = false
                return s
            }
            if search != .none, m.contains("web_search") || m.contains("web search") || m.contains("tool") || m.contains("allowed_callers") {
                s.search = search == .dynamic ? .basic : .none
                return s
            }
            return nil
        }
    }

    func firstShape(search wanted: Bool) -> Shape {
        let haiku = config.model.contains("haiku")
        // Server-side fallbacks do not exist for Haiku; the newer web search tool wants Sonnet class models or up.
        return Shape(fallbacks: !haiku, format: true, search: !wanted ? .none : (haiku ? .basic : .dynamic))
    }

    func body(_ ask: ClaudeAsk, messages: [[String: Any]], shape: Shape, stream: Bool, container: String?) -> Data? {
        var output: [String: Any] = ["effort": ask.effort]
        if shape.format, ask.schema != nil {
            output["format"] = ["type": "json_schema", "schema": Self.schemaMark] as [String: Any]
        }
        var body: [String: Any] = [
            "model": config.model,
            "max_tokens": ask.maxTokens,
            "system": [["type": "text", "text": ask.system, "cache_control": ["type": "ephemeral"]] as [String: Any]],
            "output_config": output,
            "messages": messages,
        ]
        if shape.summaries {
            body["thinking"] = ["type": "adaptive", "display": "summarized"]
        }
        if stream { body["stream"] = true }
        if shape.search != .none {
            var tool: [String: Any] = ["type": shape.search == .dynamic ? "web_search_20260318" : "web_search_20250305",
                                       "name": "web_search", "max_uses": ask.maxSearches]
            var place: [String: Any] = ["type": "approximate", "country": config.country, "timezone": config.timeZone]
            if !config.city.trimmed.isEmpty { place["city"] = config.city.trimmed }
            tool["user_location"] = place
            body["tools"] = [tool]
        }
        if shape.fallbacks { body["fallbacks"] = "default" }
        if let c = container { body["container"] = c }
        // Sorted keys: the same request is the same bytes every time (prompt caching compares bytes).
        guard let data = try? JSONSerialization.data(withJSONObject: body, options: [.sortedKeys]) else { return nil }
        guard shape.format, let schema = ask.schema, var text = String(data: data, encoding: .utf8) else { return data }
        text = text.replacingOccurrences(of: "\"\(Self.schemaMark)\"", with: schema.json)
        return text.data(using: .utf8)
    }

    func request(path: String, method: String, shape: Shape?, timeout: TimeInterval) -> URLRequest {
        var req = URLRequest(url: URL(string: config.base + path)!, timeoutInterval: timeout)
        req.httpMethod = method
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(Self.apiVersion, forHTTPHeaderField: "anthropic-version")
        if Self.useKeyHeader {
            req.setValue(config.key, forHTTPHeaderField: "x-api-key")
        } else {
            req.setValue("Bearer " + config.key, forHTTPHeaderField: "Authorization")
        }
        if !config.workspace.trimmed.isEmpty { req.setValue(config.workspace.trimmed, forHTTPHeaderField: "anthropic-workspace-id") }
        if shape?.fallbacks == true { req.setValue(Self.fallbackBeta, forHTTPHeaderField: "anthropic-beta") }
        return req
    }

    private func perform(_ req: URLRequest) async throws -> (code: Int, json: [String: Any], retryAfter: Double?) {
        var lost = 0
        while true {
            do {
                let (data, resp) = try await session.data(for: req)
                let http = resp as? HTTPURLResponse
                let json = ((try? JSONSerialization.jsonObject(with: data)) as? [String: Any]) ?? [:]
                let after = (http?.value(forHTTPHeaderField: "retry-after")).flatMap { Double($0) }
                return (http?.statusCode ?? 0, json, after)
            } catch let e as URLError {
                // The phone switched networks or the app went to the background mid-request: once more.
                if e.code == .networkConnectionLost, lost == 0 { lost += 1; continue }
                throw ClaudeError.network(e.localizedDescription)
            }
        }
    }

    static func message(of json: [String: Any], code: Int) -> String {
        let m = J.str(J.dict(json["error"])["message"])
        return m.isEmpty ? "HTTP \(code)" : m
    }

    /// The answer's text: what was written after the last tool block (searching leaves notes before it).
    static func finalText(_ content: [[String: Any]]) -> String {
        var lastTool = -1
        for (i, block) in content.enumerated() {
            let type = block["type"] as? String ?? ""
            if type.hasSuffix("tool_result") || type.hasSuffix("tool_use") { lastTool = i }
        }
        func texts(_ blocks: ArraySlice<[String: Any]>) -> String {
            blocks.filter { ($0["type"] as? String) == "text" }.compactMap { $0["text"] as? String }.joined()
        }
        let tail = texts(content[(lastTool + 1)...])
        return tail.trimmed.isEmpty ? texts(content[...]) : tail
    }

    /// Adds one response's token counts to a reply.
    static func count(_ usage: [String: Any], into reply: inout ClaudeReply, replace: Bool = false) {
        let input = J.int(usage["input_tokens"]) ?? 0
        let output = J.int(usage["output_tokens"]) ?? 0
        let read = J.int(usage["cache_read_input_tokens"]) ?? 0
        let write = J.int(usage["cache_creation_input_tokens"]) ?? 0
        let searches = J.int(J.dict(usage["server_tool_use"])["web_search_requests"]) ?? 0
        if replace {
            // Streaming: each event carries the running totals so far.
            reply.input = max(reply.input, input)
            reply.output = max(reply.output, output)
            reply.cacheRead = max(reply.cacheRead, read)
            reply.cacheWrite = max(reply.cacheWrite, write)
            reply.searches = max(reply.searches, searches)
        } else {
            reply.input += input
            reply.output += output
            reply.cacheRead += read
            reply.cacheWrite += write
            reply.searches += searches
        }
    }

    // MARK: Whole answer

    func send(_ ask: ClaudeAsk) async throws -> ClaudeReply {
        guard !config.key.isEmpty else { throw ClaudeError.noKey }
        let started = Date()
        var shape = firstShape(search: ask.search)
        var messages = ask.messages
        var container: String?
        var reply = ClaudeReply(model: config.model)
        var pauses = 0, busy = 0, flips = 0, drops = 0
        while true {
            var req = request(path: "/v1/messages", method: "POST", shape: shape, timeout: 300)
            guard let data = body(ask, messages: messages, shape: shape, stream: false, container: container) else {
                throw ClaudeError.badResponse("could not build the request")
            }
            req.httpBody = data
            let (code, json, retryAfter) = try await perform(req)
            if code == 200 {
                Self.count(J.dict(json["usage"]), into: &reply)
                if let m = json["model"] as? String { reply.model = m }
                let stop = J.str(json["stop_reason"])
                let blocks = J.dicts(json["content"])
                for b in blocks where J.str(b["type"]) == "server_tool_use" && J.str(b["name"]) == "web_search" {
                    let q = J.str(J.dict(b["input"])["query"])
                    if !q.isEmpty { reply.queries.append(q) }
                }
                if stop == "refusal" { throw ClaudeError.refused }
                if stop == "pause_turn", pauses < 5 {
                    // The server's search loop paused: hand its turn back unchanged and it carries on.
                    pauses += 1
                    messages.append(["role": "assistant", "content": blocks])
                    if let id = J.dict(json["container"])["id"] as? String { container = id }
                    continue
                }
                reply.stop = stop
                reply.text = Self.finalText(blocks)
                reply.seconds = Date().timeIntervalSince(started)
                if reply.text.trimmed.isEmpty { throw stop == "max_tokens" ? ClaudeError.cutOff : ClaudeError.badResponse("empty answer (\(stop))") }
                return reply
            }
            let message = Self.message(of: json, code: code)
            if code == 401 || code == 403, flips == 0 {
                flips += 1
                Self.useKeyHeader.toggle()
                continue
            }
            if code == 400, drops < 5, let next = shape.next(after: message) {
                drops += 1
                shape = next
                continue
            }
            if [408, 409, 429, 500, 502, 503, 504, 529].contains(code), busy < 2 {
                let wait = min(retryAfter ?? pause(busy), 20)
                busy += 1
                if wait > 0 { try await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000)) }
                continue
            }
            if flips > 0, code == 401 || code == 403 { Self.useKeyHeader.toggle() }   // neither way worked: back to the documented one
            throw ClaudeError.http(code, message)
        }
    }

    // MARK: Streamed answer

    /// Streams one answer (no tools). `onEvent` is called off the main thread.
    func stream(_ ask: ClaudeAsk, onEvent: @escaping (StreamEvent) -> Void) async throws -> ClaudeReply {
        guard !config.key.isEmpty else { throw ClaudeError.noKey }
        let started = Date()
        var shape = firstShape(search: false)
        var busy = 0, flips = 0, drops = 0
        while true {
            var req = request(path: "/v1/messages", method: "POST", shape: shape, timeout: 150)
            req.setValue("text/event-stream", forHTTPHeaderField: "Accept")
            guard let data = body(ask, messages: ask.messages, shape: shape, stream: true, container: nil) else {
                throw ClaudeError.badResponse("could not build the request")
            }
            req.httpBody = data
            let bytes: URLSession.AsyncBytes
            let resp: URLResponse
            do {
                (bytes, resp) = try await session.bytes(for: req)
            } catch let e as URLError {
                throw ClaudeError.network(e.localizedDescription)
            }
            let http = resp as? HTTPURLResponse
            let code = http?.statusCode ?? 0
            if code != 200 {
                var raw = Data()
                for try await b in bytes { raw.append(b) }
                let json = ((try? JSONSerialization.jsonObject(with: raw)) as? [String: Any]) ?? [:]
                let message = Self.message(of: json, code: code)
                let retryAfter = (http?.value(forHTTPHeaderField: "retry-after")).flatMap { Double($0) }
                if code == 401 || code == 403, flips == 0 {
                    flips += 1
                    Self.useKeyHeader.toggle()
                    continue
                }
                if code == 400, drops < 5, let next = shape.next(after: message) {
                    drops += 1
                    shape = next
                    continue
                }
                if [408, 409, 429, 500, 502, 503, 504, 529].contains(code), busy < 2 {
                    let wait = min(retryAfter ?? pause(busy), 20)
                    busy += 1
                    if wait > 0 { try await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000)) }
                    continue
                }
                if flips > 0, code == 401 || code == 403 { Self.useKeyHeader.toggle() }
                throw ClaudeError.http(code, message)
            }
            var acc = StreamReader(model: config.model)
            do {
                for try await line in bytes.lines {
                    if let ev = acc.take(line: line) { onEvent(ev) }
                    if acc.finished { break }
                }
            } catch let e as URLError {
                throw ClaudeError.network(e.localizedDescription)
            }
            if let err = acc.error {
                // An error inside the stream (overloaded): try again from the start, as for a busy reply.
                if (err.type.contains("overloaded") || err.type.contains("api_error")), busy < 2, acc.text.isEmpty {
                    busy += 1
                    let wait = pause(busy)
                    if wait > 0 { try await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000)) }
                    continue
                }
                throw ClaudeError.http(err.type.contains("overloaded") ? 529 : 500, err.message)
            }
            var reply = acc.reply
            reply.seconds = Date().timeIntervalSince(started)
            if reply.stop == "refusal" { throw ClaudeError.refused }
            if reply.text.trimmed.isEmpty {
                throw reply.stop == "max_tokens" ? ClaudeError.cutOff : ClaudeError.badResponse("empty answer (\(reply.stop))")
            }
            return reply
        }
    }

    /// Asks Anthropic whether the key is accepted (free: it only lists models).
    func check() async -> Result<String, ClaudeError> {
        guard !config.key.isEmpty else { return .failure(.noKey) }
        do {
            var (code, json, _) = try await perform(request(path: "/v1/models?limit=1", method: "GET", shape: nil, timeout: 30))
            if code == 401 || code == 403 {
                Self.useKeyHeader.toggle()
                (code, json, _) = try await perform(request(path: "/v1/models?limit=1", method: "GET", shape: nil, timeout: 30))
                if code == 401 || code == 403 { Self.useKeyHeader.toggle() }
            }
            if code == 200 { return .success("Anthropic accepted the key.") }
            return .failure(.http(code, Self.message(of: json, code: code)))
        } catch let e as ClaudeError {
            return .failure(e)
        } catch {
            return .failure(.network(error.localizedDescription))
        }
    }
}

/// Reads the server-sent events of one streamed answer, line by line.
struct StreamReader {
    struct StreamError { var type: String; var message: String }

    private var types: [Int: String] = [:]
    private var texts: [Int: String] = [:]
    private var inputs: [Int: String] = [:]
    private var order: [Int] = []
    var reply: ClaudeReply
    var error: StreamError?
    var finished = false

    init(model: String) {
        reply = ClaudeReply(model: model)
    }

    /// The answer so far: the text written after the last tool block.
    var text: String {
        var lastTool = -1
        for (n, i) in order.enumerated() {
            let t = types[i] ?? ""
            if t.hasSuffix("tool_result") || t.hasSuffix("tool_use") { lastTool = n }
        }
        let after = order.dropFirst(lastTool + 1).filter { types[$0] == "text" }.compactMap { texts[$0] }.joined()
        if !after.trimmed.isEmpty { return after }
        return order.filter { types[$0] == "text" }.compactMap { texts[$0] }.joined()
    }

    mutating func take(line: String) -> StreamEvent? {
        guard line.hasPrefix("data:") else { return nil }
        let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
        guard let d = payload.data(using: .utf8),
              let ev = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] else { return nil }
        let out = apply(ev)
        reply.text = text
        return out
    }

    mutating func apply(_ ev: [String: Any]) -> StreamEvent? {
        switch J.str(ev["type"]) {
        case "message_start":
            let m = J.dict(ev["message"])
            let model = J.str(m["model"])
            if !model.isEmpty { reply.model = model }
            ClaudeClient.count(J.dict(m["usage"]), into: &reply, replace: true)
        case "content_block_start":
            let i = J.int(ev["index"]) ?? order.count
            let b = J.dict(ev["content_block"])
            let t = J.str(b["type"])
            if types[i] == nil { order.append(i) }
            types[i] = t
            if t == "text" { texts[i] = b["text"] as? String ?? "" }
            if t == "server_tool_use" || t == "tool_use" { inputs[i] = "" }
        case "content_block_delta":
            let i = J.int(ev["index"]) ?? 0
            let d = J.dict(ev["delta"])
            switch J.str(d["type"]) {
            case "text_delta":
                let s = d["text"] as? String ?? ""
                texts[i, default: ""] += s
                return s.isEmpty ? nil : .text(s)
            case "thinking_delta":
                let s = d["thinking"] as? String ?? ""
                return s.isEmpty ? nil : .thinking(s)
            case "input_json_delta":
                inputs[i, default: ""] += d["partial_json"] as? String ?? ""
            default:
                break
            }
        case "content_block_stop":
            let i = J.int(ev["index"]) ?? 0
            if let raw = inputs[i], let d = raw.data(using: .utf8),
               let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] {
                let q = J.str(o["query"])
                if !q.isEmpty {
                    reply.queries.append(q)
                    return .search(q)
                }
            }
        case "message_delta":
            let stop = J.str(J.dict(ev["delta"])["stop_reason"])
            if !stop.isEmpty { reply.stop = stop }
            ClaudeClient.count(J.dict(ev["usage"]), into: &reply, replace: true)
        case "message_stop":
            finished = true
        case "error":
            let e = J.dict(ev["error"])
            error = StreamError(type: J.str(e["type"]), message: J.str(e["message"]))
            finished = true
        default:
            break
        }
        return nil
    }
}
