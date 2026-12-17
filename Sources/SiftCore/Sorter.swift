import Foundation

/// Runs `claude -p` on the user's subscription. Never `--bare` (that needs an API key).
public enum Claude {
    public enum Failure: Error, CustomStringConvertible {
        case notInstalled, notLoggedIn(String), usageLimit(String), failed(String)
        /// Fixed in Settings: Claude Code is missing or signed out.
        public var needsSettings: Bool {
            switch self {
            case .notInstalled, .notLoggedIn: true
            default: false
            }
        }

        public var description: String {
            switch self {
            case .notInstalled: "Claude Code is not installed"
            case .notLoggedIn(let s): "Claude Code needs you to log in again. \(s)"
            case .usageLimit(let s): "Usage limit reached. \(s)"
            case .failed(let s): s
            }
        }
    }

    /// Sends `prompt` and returns the structured JSON object matching `schema`.
    public static func run(prompt: String, schema: String, job: Job, settings: SiftSettings, cwd: URL,
                           tools: String = "", timeout: TimeInterval = 900) -> Result<[String: Any], Failure> {
        guard let exe = settings.claudePath ?? Shell.which("claude") else { return .failure(.notInstalled) }
        var args = ["-p", "--model", job.model, "--effort", job.effort, "--output-format", "json",
                    "--json-schema", schema, "--no-session-persistence", "--tools", tools]
        if !tools.isEmpty { args += ["--permission-mode", "bypassPermissions"] }
        // The default account runs with CLAUDE_CONFIG_DIR unset: setting it to ~/.claude reads another login.
        var env = settings.claudeConfigDir.map { ["CLAUDE_CONFIG_DIR": $0] } ?? [:]
        // Safe mode skips the user's CLAUDE.md, skills, plugins and hooks: their house rules ("start every reply with
        // my name") would land in saved fields. As a variable, because an older Claude Code ignores it.
        env["CLAUDE_CODE_SAFE_MODE"] = "1"
        let r = Shell.run(exe, args, cwd: cwd, stdin: prompt, env: env, timeout: timeout)
        guard let data = r.stdout.data(using: .utf8),
              let outer = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return .failure(classify(r.stderr + r.stdout))
        }
        let result = outer["result"] as? String ?? ""
        if (outer["is_error"] as? Bool) == true { return .failure(classify(result)) }
        if let s = outer["structured_output"] as? [String: Any] { return .success(s) }
        if let obj = parseJSON(result) { return .success(obj) }
        return .failure(.failed("Unreadable answer: \(result.prefix(200))"))
    }

    public static func isInstalled(_ settings: SiftSettings) -> Bool {
        (settings.claudePath ?? Shell.which("claude")).map { FileManager.default.isExecutableFile(atPath: $0) } ?? false
    }

    static func classify(_ text: String) -> Failure {
        let t = text.lowercased()
        if t.contains("authenticate") || t.contains("log in") || t.contains("login") || t.contains("oauth") {
            return .notLoggedIn(String(text.prefix(160)))
        }
        if t.contains("limit") && (t.contains("usage") || t.contains("reached") || t.contains("rate")) {
            return .usageLimit(String(text.prefix(160)))
        }
        return .failed(String(text.prefix(300)))
    }

    static func parseJSON(_ s: String) -> [String: Any]? {
        guard let start = s.firstIndex(of: "{"), let end = s.lastIndex(of: "}") else { return nil }
        let body = String(s[start...end])
        return (try? JSONSerialization.jsonObject(with: Data(body.utf8))) as? [String: Any]
    }
}

/// Persistent sorter state in `~/Sift/.sift/state.json` (not git-tracked).
public struct SorterState: Codable, Sendable {
    public var pausedUntil: Date?
    public var lastError: String?
    public var lastRun: Date?
    public var lastMaintenance: Date?

    public init() {}
}

/// Sorts new Items by Intent in batches, about a minute after the last capture.
/// Unsure Items go to Triage. Pauses near usage limits.
public final class Sorter: @unchecked Sendable {
    public static let shared = Sorter(library: .shared)
    let lib: Library
    private let queue = DispatchQueue(label: "sift.sorter")
    private var pending: DispatchWorkItem?
    private var running = false
    /// Called on the main thread after a batch changes files, or when state changes.
    public var onChange: (@Sendable () -> Void)?

    public init(library: Library) { lib = library }

    var stateURL: URL { lib.stateDir.appending(path: "state.json") }

    public func state() -> SorterState {
        guard let d = try? Data(contentsOf: stateURL) else { return SorterState() }
        let dec = JSONDecoder(); dec.dateDecodingStrategy = .iso8601
        return (try? dec.decode(SorterState.self, from: d)) ?? SorterState()
    }

    private let stateLock = NSLock()

    func setState(_ change: (inout SorterState) -> Void) {
        stateLock.lock(); defer { stateLock.unlock() }
        var s = state()
        change(&s)
        let enc = JSONEncoder(); enc.dateEncodingStrategy = .iso8601; enc.outputFormatting = .prettyPrinted
        try? enc.encode(s).write(to: stateURL, options: .atomic)
    }

    /// Schedules a batch `delay` seconds from now (each new capture pushes it back).
    public func schedule(after delay: Double? = nil) {
        queue.async { [self] in
            pending?.cancel()
            let work = DispatchWorkItem { [self] in runBatch() }
            pending = work
            queue.asyncAfter(deadline: .now() + (delay ?? lib.loadSettings().sortDelaySeconds), execute: work)
        }
    }

    /// Clears a pause (e.g. after signing in again) and sorts now.
    public func resume() {
        setState { $0.pausedUntil = nil; $0.lastError = nil }
        schedule(after: 1)
    }

    private func runBatch() {
        guard !running else { return }
        if let until = state().pausedUntil, until > Date() {
            queue.asyncAfter(deadline: .now() + until.timeIntervalSinceNow + 5) { [self] in runBatch() }
            return
        }
        // Wait for links still being fetched (saved in the last 20 s with no text yet).
        let fresh = lib.loadAll().filter { $0.status == .new }
        let waiting = fresh.filter { $0.url != nil && $0.body.isEmpty && Date().timeIntervalSince($0.created) < 20 }
        if !waiting.isEmpty { schedule(after: 10); return }
        guard !fresh.isEmpty else { return }
        running = true
        defer { running = false }
        let batch = Array(fresh.sorted { $0.created < $1.created }.prefix(12))
        let settings = lib.loadSettings()
        let intents = lib.loadIntents()
        let context = lib.loadAll().filter { $0.kind.isOwn && $0.isOpen && $0.status != .new }
        let stories = lib.loadStories().filter { Date().timeIntervalSince($0.created) < 14 * 86400 }
            .sorted { $0.created > $1.created }
        switch Claude.run(prompt: SortPrompt.make(batch, own: context, stories: stories, intents: intents, settings: settings),
                          schema: SortPrompt.schema(intents), job: settings.job("sort"), settings: settings, cwd: lib.root) {
        case .success(let obj):
            apply(obj, to: batch, intents: intents, settings: settings)
            setState { $0.lastRun = Date(); $0.lastError = nil }
            let skipped = batch.filter { lib.load($0.id)?.status == .new }
            if fresh.count > batch.count { schedule(after: 2) }
            else if !skipped.isEmpty { schedule(after: 300) }
        case .failure(let f):
            // Switched account mid-run: this failure belongs to the old one, so retry as the new one.
            if lib.loadSettings().claudeConfigDir != settings.claudeConfigDir { schedule(after: 1); return }
            switch f {
            case .usageLimit:
                setState { $0.pausedUntil = Date().addingTimeInterval(30 * 60); $0.lastError = f.description }
                schedule(after: 30 * 60 + 5)
            case .notLoggedIn, .notInstalled:
                // Wait for a sign-in; `resume()` retries. Also retry hourly.
                setState { $0.lastError = f.description }
                schedule(after: 3600)
            case .failed:
                setState { $0.lastError = f.description }
                schedule(after: 10 * 60)
            }
        }
        let cb = onChange
        DispatchQueue.main.async { cb?() }
    }

    func apply(_ obj: [String: Any], to batch: [Item], intents: [Intent], settings: SiftSettings) {
        let answers = (obj["items"] as? [[String: Any]]) ?? []
        let known = Set(intents.map(\.id))
        let news = Set(SortPrompt.news(intents))
        var stories = lib.loadStories()
        for a in answers {
            guard let id = a["id"] as? String, batch.contains(where: { $0.id == id }),
                  // Deleted while Claude was sorting: leave it deleted.
                  var item = lib.load(id), item.status == .new else { continue }
            // Never replace the user's own words.
            if let t = a["title"] as? String, !t.isEmpty, item.source != .you { item.title = Writer.clean(t, name: settings.name) }
            if let k = (a["kind"] as? String).flatMap(Kind.init(rawValue:)), !item.kind.isOwn { item.kind = k }
            // An Intent the user chose (confidence 1: picked before sorting, or captured as a Problem or Idea) wins over
            // the sorter's guess, unless that Intent was deleted meanwhile.
            let chosen = item.confidence == 1 ? item.intent.flatMap { known.contains($0) ? $0 : nil } : nil
            let guess = (a["intent"] as? String).map(Frontmatter.intentID).flatMap { known.contains($0) ? $0 : nil }
            let intent = chosen ?? guess ?? intents.last?.id ?? "reference"
            item.intent = intent
            // 1 means the user chose: a guess stays below it.
            item.confidence = chosen != nil ? 1 : (guess == nil ? 0 : (a["confidence"] as? Double).map { min($0, 0.99) })
            item.alt = (a["alt"] as? String).map(Frontmatter.intentID).flatMap { known.contains($0) && $0 != intent ? $0 : nil }
            // A why written at capture (⌘↩) is the user's choice: keep it.
            if item.source != .you || item.why.isEmpty { item.why = Writer.clean(a["why"] as? String ?? "", name: settings.name) }
            item.summary = Writer.clean(a["summary"] as? String ?? "", name: settings.name)
            item.next = Writer.clean(a["next"] as? String ?? "", name: settings.name)
            applyStep(a, to: &item, settings: settings)
            item.command = (a["command"] as? String).flatMap { $0.isEmpty ? nil : $0 }
            item.scopeGuard = (a["scope_guard"] as? String).map { Writer.clean($0, name: settings.name) }.flatMap { $0.isEmpty ? nil : $0 }
            item.tags = (a["tags"] as? [String]) ?? []
            item.related = ((a["related"] as? [String]) ?? []).filter { lib.load($0) != nil }
            if news.contains(intent), let st = (a["story"] as? String)?.trimmingCharacters(in: .whitespaces), !st.isEmpty {
                // Duplicate news merges into one Story.
                item.story = lib.story(titled: st, existing: stories)
                if !stories.contains(where: { $0.id == item.story }) {
                    stories.append(Story(id: item.story!, title: st, created: Date()))
                }
            }
            item.sorted = Date()
            if (item.confidence ?? 0) < settings.triageBelow {
                item.status = .triage
                let alt = item.alt.map { ", maybe \(intents.title($0))" } ?? ""
                item.unsure = "Sift thinks \(intents.title(intent))\(alt)."
            } else {
                item.status = .sorted
                item.unsure = nil
            }
            lib.save(item, message: "Sort \(item.id) → \(intent)\(item.status == .triage ? " (triage)" : "")")
        }
    }

    /// `do` and `minutes` from one answer, cleaned: a title of at most 8 words, minutes from the fixed steps.
    func applyStep(_ a: [String: Any], to item: inout Item, settings: SiftSettings) {
        let words = Writer.clean(a["do"] as? String ?? "", name: settings.name).split(whereSeparator: { $0.isWhitespace })
        item.step = words.prefix(8).joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: "."))
        if let m = (a["minutes"] as? Int) ?? (a["minutes"] as? Double).map({ Int($0) }) {
            item.minutes = Self.minuteSteps.min { abs($0 - m) < abs($1 - m) }
        }
    }

    public static let minuteSteps = [5, 10, 15, 30, 45, 60, 120]

    // MARK: Next steps for Items sorted before `do` existed

    private var filling = false

    /// One background batch: sorted Items in an Intent with a Start text that have no `do` get `do` and `minutes`,
    /// nothing else. Runs after launch and hourly; does nothing when every Item has one.
    public func fillSteps() {
        queue.async { [self] in
            guard !filling, state().pausedUntil.map({ $0 < Date() }) ?? true else { return }
            let startable = Set(lib.loadIntents().filter(\.canStart).map(\.id))
            let missing = lib.loadAll().filter { $0.status == .sorted && $0.step.isEmpty && startable.contains($0.intent ?? "") }
            guard !missing.isEmpty else { return }
            filling = true
            defer { filling = false }
            let settings = lib.loadSettings()
            let batch = Array(missing.sorted { $0.created > $1.created }.prefix(30))
            guard case .success(let obj) = Claude.run(prompt: SortPrompt.steps(batch, settings: settings), schema: SortPrompt.stepsSchema,
                                                      job: settings.job("sort"), settings: settings, cwd: lib.root) else { return }
            for a in (obj["items"] as? [[String: Any]]) ?? [] {
                guard let id = a["id"] as? String, batch.contains(where: { $0.id == id }),
                      var item = lib.load(id), item.step.isEmpty else { continue }
                applyStep(a, to: &item, settings: settings)
                guard !item.step.isEmpty else { continue }
                lib.save(item, message: "Next step for \(item.id)")
            }
            let cb = onChange
            DispatchQueue.main.async { cb?() }
        }
    }

    // MARK: Expiry and keep-or-drop

    /// Each Intent says what happens to an Item left alone: an `expire` Intent's Items are Done after its days; an `ask`
    /// Intent's Items untouched that long come back to Triage as "keep or drop". Nothing is deleted.
    public func maintain(now: Date = Date()) {
        let intents = lib.loadIntents()
        for var item in lib.loadAll() where item.status == .sorted {
            guard let intent = intents.named(item.intent) else { continue }
            let since = item.sorted ?? item.created
            let touched = item.touched ?? since
            switch intent.left {
            case .expire(let days) where now.timeIntervalSince(since) > Double(days) * 86400:
                item.status = .done
                item.doneAt = now
                lib.save(item, message: "Expire \(item.id)")
            case .ask(let days) where now.timeIntervalSince(touched) > Double(days) * 86400:
                item.status = .triage
                item.unsure = "Untouched for \(days) days. Keep or drop?"
                item.touched = now
                lib.save(item, message: "Keep or drop? \(item.id)")
            default: break
            }
        }
        setState { $0.lastMaintenance = now }
    }
}
