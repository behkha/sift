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
    /// Links already read for what they change about a no (`Sorter.key`): once for each verdict.
    public var compared: [String]?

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
        readNoes()
    }

    /// Writes down why a run failed and says after how many seconds to try again.
    private func delay(after f: Claude.Failure) -> Double {
        switch f {
        case .usageLimit:
            setState { $0.pausedUntil = Date().addingTimeInterval(30 * 60); $0.lastError = f.description }
            return 30 * 60 + 5
        case .notLoggedIn, .notInstalled:
            // Wait for a sign-in; `resume()` retries. Also retry hourly.
            setState { $0.lastError = f.description }
            return 3600
        case .failed:
            setState { $0.lastError = f.description }
            return 10 * 60
        }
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
        let batch = Array(fresh.sorted { $0.created < $1.created }.prefix(12)), asked = Date()
        let settings = lib.loadSettings()
        let intents = lib.loadIntents()
        let all = lib.loadAll()
        let context = all.filter { $0.kind.isOwn && $0.isOpen && $0.status != .new }
        let noes = all.filter { $0.state == .no && !$0.isUnread }
        let stories = lib.loadStories().filter { Date().timeIntervalSince($0.created) < 14 * 86400 }
            .sorted { $0.created > $1.created }
        switch Claude.run(prompt: SortPrompt.make(batch, own: context, noes: noes, stories: stories, intents: intents, settings: settings),
                          schema: SortPrompt.schema(intents), job: settings.job("sort"), settings: settings, cwd: lib.root) {
        case .success(let obj):
            apply(obj, to: batch, intents: intents, settings: settings, asked: asked)
            setState { $0.lastRun = Date(); $0.lastError = nil }
            let skipped = batch.filter { lib.load($0.id)?.status == .new }
            if fresh.count > batch.count { schedule(after: 2) }
            else if !skipped.isEmpty { schedule(after: 300) }
        case .failure(let f):
            // Switched account mid-run: this failure belongs to the old one, so retry as the new one.
            if lib.loadSettings().claudeConfigDir != settings.claudeConfigDir { schedule(after: 1); return }
            schedule(after: delay(after: f))
        }
        let cb = onChange
        DispatchQueue.main.async { cb?() }
    }

    func apply(_ obj: [String: Any], to batch: [Item], intents: [Intent], settings: SiftSettings, asked: Date = Date()) {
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
                item.status = .untried
                item.unsure = nil
            }
            lib.save(item, message: "Sort \(item.id) → \(intent)\(item.status == .triage ? " (triage)" : "")")
            applyChanges(a, from: item, settings: settings, asked: asked)
        }
    }

    /// The noes this Item answers: each is ready again, with what is true today. A line with a number that is neither in
    /// the Item nor in the reason is left out: the user would act on it. So is one for a no given since Claude was asked.
    func applyChanges(_ a: [String: Any], from item: Item, settings: SiftSettings, asked: Date = Date()) {
        for c in (a["changes"] as? [[String: Any]]) ?? [] {
            guard let id = c["id"] as? String, id != item.id, let no = lib.load(id), no.state == .no,
                  (no.doneAt ?? .distantPast) <= asked else { continue }
            let now = Fetcher.firstLine(Writer.clean(c["now"] as? String ?? "", name: settings.name), max: 240)
            guard !now.isEmpty, Grounded.numbers(of: now, in: [item.title, item.body, no.outcome ?? "", no.title]) else { continue }
            lib.change(id, now: now, by: item.id)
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
            let missing = lib.loadAll().filter { $0.status == .untried && $0.step.isEmpty && startable.contains($0.intent ?? "") }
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

    // MARK: Noes

    /// Reading a no the user is looking at must not wait behind a sorting batch: it has its own queue.
    private let noQueue = DispatchQueue(label: "sift.noes")
    private var noAgain: DispatchWorkItem?
    /// Links that could not be read just now: when to try again, and how often it failed.
    private var waiting: [String: Date] = [:]
    private var misses: [String: Int] = [:]
    /// Lines an answer left out: asked about once more.
    private var leftOut: Set<String> = []

    /// Reads every no written down as one line (title, tries, dates, reason, step, and what in the library changed it),
    /// then looks again at noes whose link was saved a second time. Lines typed while one call runs go in the next.
    /// Offline or signed out: the lines stay as typed and are read later.
    public func readNoes() {
        noQueue.async { [self] in readNow() }
    }

    private func readAgain(after seconds: Double) {
        noAgain?.cancel()
        let work = DispatchWorkItem { [self] in readNow() }
        noAgain = work
        noQueue.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    private func readNow() {
        let all = lib.loadAll()
        let batch = Array(all.filter(\.isUnread).sorted { $0.created < $1.created }.prefix(10))
        let done = Set(state().compared ?? [])
        let again = all.filter { $0.state == .no }.compactMap { i in
            i.changed.last { $0.hasPrefix("http") && !done.contains(Self.key(i, $0)) && (waiting[Self.key(i, $0)] ?? .distantPast) <= Date() }.map { (i, $0) }
        }
        guard !batch.isEmpty || !again.isEmpty else { return }
        if let until = state().pausedUntil, until > Date() { readAgain(after: until.timeIntervalSinceNow + 5); return }
        let settings = lib.loadSettings()
        if !batch.isEmpty {
            let shelf = Array(all.filter { $0.kind != .thing && $0.status != .new && $0.state != .gone }.sorted { $0.created > $1.created }.prefix(80))
            switch Claude.run(prompt: NoPrompt.read(batch, shelf: shelf, settings: settings), schema: NoPrompt.readSchema,
                              job: settings.job("sort"), settings: settings, cwd: lib.root, timeout: 300) {
            case .success(let obj):
                applyRead(obj, to: batch, shelf: shelf, settings: settings)
                setState { $0.lastError = nil }
            case .failure(let f):
                readAgain(after: lib.loadSettings().claudeConfigDir != settings.claudeConfigDir ? 1 : delay(after: f))
                notify()
                return
            }
        }
        for (no, url) in again {
            let key = Self.key(no, url)
            // Offline, a page that gives nothing, or a broken answer: three times in a run of the app, not for ever.
            func later(_ seconds: Double, counts: Bool = true) {
                if counts { misses[key, default: 0] += 1 }
                guard misses[key] ?? 0 < 3 else { waiting[key] = .distantFuture; return }
                waiting[key] = Date().addingTimeInterval(seconds - 5)
                readAgain(after: seconds)
            }
            let page = Self.wait { await Fetcher.fetch(url).text }
            guard !page.isEmpty else { later(3600); continue }
            switch Claude.run(prompt: NoPrompt.compare(no, page: page, settings: settings), schema: NoPrompt.nowSchema, job: settings.job("sort"),
                              settings: settings, cwd: lib.root, timeout: 180) {
            case .success(let obj):
                setState { $0.compared = ($0.compared ?? []) + [key]; $0.lastError = nil }
                let now = Fetcher.firstLine(Writer.clean(obj["now"] as? String ?? "", name: settings.name), max: 240)
                // A verdict given meanwhile counts more than what was known before it.
                if !now.isEmpty, Grounded.numbers(of: now, in: [page, no.outcome ?? "", no.title]), lib.load(no.id)?.doneAt == no.doneAt {
                    lib.change(no.id, now: now, by: url)
                }
            case .failure(.failed): later(600)
            case .failure(let f): later(delay(after: f), counts: false)
            }
        }
        notify()
        if lib.loadAll().contains(where: \.isUnread) { readNoes() }
    }

    /// A link of a no since its latest verdict: saved again after the next one, it is read again.
    private static func key(_ no: Item, _ url: String) -> String { "\(no.id) \(url) \(Int(no.doneAt?.timeIntervalSince1970 ?? 0))" }

    private func notify() {
        let cb = onChange
        DispatchQueue.main.async { cb?() }
    }

    /// Fills what the user has not filled or changed meanwhile, and marks each line as read. One the answer left out is
    /// asked about once more, then it stays as typed.
    func applyRead(_ obj: [String: Any], to batch: [Item], shelf: [Item], settings: SiftSettings) {
        let answers = Dictionary(((obj["noes"] as? [[String: Any]]) ?? []).compactMap { a in (a["id"] as? String).map { ($0, a) } },
                                 uniquingKeysWith: { a, _ in a })
        for typed in batch {
            guard var it = lib.load(typed.id), it.isUnread else { continue }
            if answers[it.id] == nil, leftOut.insert(it.id).inserted { continue }
            let a = answers[it.id] ?? [:]
            func text(_ k: String, max: Int) -> String { Fetcher.firstLine(Writer.clean(a[k] as? String ?? "", name: settings.name), max: max) }
            if it.title == typed.title, it.title == Fetcher.firstLine(it.body, max: 120), !text("title", max: 80).isEmpty { it.title = text("title", max: 80) }
            // Tried again before the line was read: its reason and what changed it are those of an older no.
            let since = (it.doneAt ?? it.created).timeIntervalSince(it.created) > 1
            if it.outcome == nil, !since, !text("reason", max: 300).isEmpty { it.outcome = text("reason", max: 300) }
            if it.tries == [Capture.unreadTry], !a.isEmpty { it.tries = Self.tries(a["tries"] as? [[String: Any]] ?? [], reason: it.outcome ?? "", given: a["when"] as? String) }
            if it.step.isEmpty { applyStep(a, to: &it, settings: settings) }
            it.sorted = Date()
            lib.save(it, message: "Read \(it.id)")
            let by = shelf.filter { ((a["changed_by"] as? [String]) ?? []).contains($0.id) }
            let now = text("now", max: 240)
            guard !since, !by.isEmpty, !now.isEmpty, it.state == .no,
                  Grounded.numbers(of: now, in: by.flatMap { [$0.title, $0.summary, $0.body] } + [it.outcome ?? "", it.body]) else { continue }
            for b in by { lib.change(it.id, now: now, by: b.id) }
        }
    }

    /// Dated tries, oldest first, unknown dates before known ones. No try at all: dropped without trying.
    static func tries(_ raw: [[String: Any]], reason: String, given: String?) -> [String] {
        let today = LooseDate(day: Date())
        func day(_ s: String?) -> LooseDate? { s.flatMap(LooseDate.init).flatMap { $0.date <= today.date || $0.raw == String(today.raw.prefix(4)) ? $0 : nil } }
        guard !raw.isEmpty else { return [Try(date: day(given), result: .skip, words: reason).raw] }
        var list = raw.prefix(20).map { t in
            Try(date: day(t["when"] as? String), result: .no, words: Fetcher.firstLine(ItemEdit.trim(t["words"] as? String ?? ""), max: 200))
        }
        list = list.enumerated().sorted {
            ($0.element.date?.date ?? .distantPast, $0.offset) < ($1.element.date?.date ?? .distantPast, $1.offset)
        }.map(\.element)
        if list[list.count - 1].words.isEmpty { list[list.count - 1].words = reason }
        return list.map(\.raw)
    }

    /// Asks the web once whether the month's no is out of date: search and fetch only, one short answer that names its
    /// source. `done(false)`: Claude or the web was not there, ask again later.
    public func lookUp(_ id: String, done: @escaping @Sendable (Bool) -> Void) {
        noQueue.async { [self] in
            guard let no = lib.load(id), no.state == .no, no.changed.isEmpty, !no.isUnread else { return done(true) }
            if let until = state().pausedUntil, until > Date() { return done(false) }
            let settings = lib.loadSettings()
            guard case .success(let obj) = Claude.run(prompt: NoPrompt.web(no, settings: settings), schema: NoPrompt.webSchema, job: settings.job("sort"),
                                                      settings: settings, cwd: lib.root, tools: "WebSearch,WebFetch", timeout: 300) else { return done(false) }
            let now = Fetcher.firstLine(Writer.clean(obj["now"] as? String ?? "", name: settings.name), max: 240)
            let url = ItemEdit.trim(obj["url"] as? String ?? ""), quote = obj["quote"] as? String ?? ""
            let known = [quote, no.outcome ?? "", no.title]
            guard !now.isEmpty, !quote.isEmpty, let u = URL(string: url), ["http", "https"].contains(u.scheme ?? ""),
                  Grounded.numbers(of: now, in: known) else { return done(true) }
            // The page itself has the last word on numbers, when it can be read whole.
            let page = Self.wait { await Fetcher.fetch(url).text }
            if (400..<19_000).contains(page.count), !Grounded.numbers(of: now, in: [page, no.outcome ?? "", no.title]) { return done(true) }
            // Given a verdict or another change while Claude searched: that one counts.
            if let still = lib.load(id), still.changed.isEmpty, still.doneAt == no.doneAt {
                lib.change(id, now: now, by: url)
                // Claude read this page already.
                setState { $0.compared = ($0.compared ?? []) + [Self.key(no, url)] }
            }
            notify()
            done(true)
        }
    }

    /// Runs async work to its end from this serial queue.
    private static func wait(_ work: @escaping @Sendable () async -> String) -> String {
        final class Box: @unchecked Sendable { var s = "" }
        let box = Box(), sem = DispatchSemaphore(value: 0)
        Task.detached { box.s = await work(); sem.signal() }
        sem.wait()
        return box.s
    }

    // MARK: Expiry and keep-or-drop

    /// Each Intent says what happens to an Item left alone: an `expire` Intent's Items are Done after its days; an `ask`
    /// Intent's Items untouched that long come back to Triage as "keep or drop". Nothing is deleted.
    public func maintain(now: Date = Date()) {
        let intents = lib.loadIntents()
        for var item in lib.loadAll() where item.status == .untried {
            guard let intent = intents.named(item.intent) else { continue }
            let since = item.sorted ?? item.created
            let touched = item.touched ?? since
            switch intent.left {
            // Something started, or tried before, never ends as news that ran out.
            case .expire(let days) where item.started == nil && item.tries.isEmpty && now.timeIntervalSince(since) > Double(days) * 86400:
                item.status = .works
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
