import Foundation

/// The library on disk: `~/Sift`, one markdown file per Item in `items/`, Briefs in `briefs/`,
/// Stories in `stories/`, `settings.json`, all git-tracked (ADR 0002).
public final class Library: @unchecked Sendable {
    public let root: URL
    public var items: URL { root.appending(path: "items", directoryHint: .isDirectory) }
    public var briefs: URL { root.appending(path: "briefs", directoryHint: .isDirectory) }
    public var stories: URL { root.appending(path: "stories", directoryHint: .isDirectory) }
    public var recipes: URL { root.appending(path: "recipes", directoryHint: .isDirectory) }
    /// Conversations with Claude, one markdown file each (ADR 0007).
    public var chats: URL { root.appending(path: "chats", directoryHint: .isDirectory) }
    public var settingsURL: URL { root.appending(path: "settings.json") }
    public var stateDir: URL { root.appending(path: ".sift", directoryHint: .isDirectory) }

    private let queue = DispatchQueue(label: "sift.library")
    private let gitQueue = DispatchQueue(label: "sift.git")
    private var commitWork: DispatchWorkItem?
    private var pendingMessages: [String] = []

    /// `~/Sift`, or `$SIFT_LIBRARY` (used to check the UI against a seeded test library).
    public static let shared = Library(root: ProcessInfo.processInfo.environment["SIFT_LIBRARY"]
        .map { URL(fileURLWithPath: $0, isDirectory: true) }
        ?? FileManager.default.homeDirectoryForCurrentUser.appending(path: "Sift", directoryHint: .isDirectory))

    public init(root: URL) {
        self.root = root
    }

    /// Creates folders, settings, README and the git repo on first run, and moves an older library to Intent files
    /// once (ADR 0006). Only the app calls this; `sift-mcp` reads an unmigrated library as the starters.
    public func prepare() {
        let fm = FileManager.default
        // Only a library that never had Recipes gets the starters: one the user deleted stays deleted.
        let seedRecipes = !fm.fileExists(atPath: recipes.path)
        let fresh = !fm.fileExists(atPath: items.path)
        // An older library moves first, so its "before" commit holds only what the user had.
        if !fresh, !fm.fileExists(atPath: intentsDir.path) { migrateToIntentFiles() }
        for dir in [root, items, briefs, stories, recipes, chats, stateDir] {
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        // git drops empty folders; keep them so Claude Code always finds items/, briefs/, stories/, recipes/, chats/.
        for dir in [items, briefs, stories, recipes, chats] where !fm.fileExists(atPath: dir.appending(path: ".gitkeep").path) {
            fm.createFile(atPath: dir.appending(path: ".gitkeep").path, contents: nil)
            commit("Library folders")
        }
        if seedRecipes { Recipe.starters.forEach(save) }
        if !fm.fileExists(atPath: intentsDir.path) { writeStarters(Intent.starters()) }
        if !fm.fileExists(atPath: settingsURL.path) { saveSettings(SiftSettings()) }
        let readme = root.appending(path: "README.md")
        if !fm.fileExists(atPath: readme.path) {
            try? Self.readme.write(to: readme, atomically: true, encoding: .utf8)
        }
        updateReadme(readme)
        let ignore = root.appending(path: ".gitignore")
        if !fm.fileExists(atPath: ignore.path) {
            try? ".sift/\n.DS_Store\n".write(to: ignore, atomically: true, encoding: .utf8)
        }
        if !fm.fileExists(atPath: root.appending(path: ".git").path), let git = Shell.which("git") {
            Shell.run(git, ["init", "-q"], cwd: root)
            commit("Sift library")
        }
        if !fresh { writeFirstTries() }
    }

    /// Adds what tries and noes look like to a README an older Sift wrote. The user's own changes to it stay.
    private func updateReadme(_ url: URL) {
        guard let text = try? String(contentsOf: url, encoding: .utf8), !text.contains("`tries`"),
              let r = text.range(of: "\n- `status`: new (not sorted yet), sorted, triage (waiting for you), done, dropped\n") else { return }
        queueWrite(text.replacingCharacters(in: r, with: "\n\(Self.readmeTries)\n")
            .replacingOccurrences(of: "docs, problem, idea, link\n", with: "docs, problem, idea, link, thing (from life)\n"), to: url)
        commit("README")
    }

    // MARK: SiftSettings

    public func loadSettings() -> SiftSettings {
        guard let data = try? Data(contentsOf: settingsURL),
              let s = try? JSONDecoder().decode(SiftSettings.self, from: data) else { return SiftSettings() }
        return s
    }

    public func saveSettings(_ s: SiftSettings) {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        if let data = try? enc.encode(s) { try? data.write(to: settingsURL, options: .atomic) }
    }

    // MARK: Items

    public func url(for id: String) -> URL { items.appending(path: "\(id).md") }

    public func loadAll() -> [Item] {
        let fm = FileManager.default
        guard let names = try? fm.contentsOfDirectory(atPath: items.path) else { return [] }
        return names.filter { $0.hasSuffix(".md") }.compactMap { name in
            let id = String(name.dropLast(3))
            guard let text = try? String(contentsOf: items.appending(path: name), encoding: .utf8) else { return nil }
            return Frontmatter.decode(id: id, text: text)
        }
    }

    /// The Item saved from this URL, if any. Reads only each file's frontmatter head.
    public func find(url: String) -> Item? {
        let needle = "url: \(Frontmatter.quote(url))"
        let names = (try? FileManager.default.contentsOfDirectory(atPath: items.path)) ?? []
        for name in names where name.hasSuffix(".md") {
            guard let h = FileHandle(forReadingAtPath: items.appending(path: name).path) else { continue }
            let head = String(decoding: h.readData(ofLength: 4096), as: UTF8.self)
            try? h.close()
            if head.contains(needle) { return load(String(name.dropLast(3))) }
        }
        return nil
    }

    public func load(_ id: String) -> Item? {
        guard let text = try? String(contentsOf: url(for: id), encoding: .utf8) else { return nil }
        return Frontmatter.decode(id: id, text: text)
    }

    /// Writes the Item file and schedules a git commit.
    public func save(_ item: Item, message: String? = nil) {
        queueWrite(Frontmatter.encode(item), to: url(for: item.id))
        commit(message ?? "Update \(item.id)")
    }

    /// Writes a library file on the library's queue, so two writers never interleave.
    func queueWrite(_ text: String, to url: URL) {
        queue.sync { try? text.write(to: url, atomically: true, encoding: .utf8) }
    }

    /// A file taken out of the library, kept in memory so it can be put back as it was.
    public struct Removed: Sendable {
        public let url: URL
        public let text: String
        public var id: String { url.deletingPathExtension().lastPathComponent }
    }

    /// Deletes an Item or Recipe file. Git history still has every committed version.
    public func remove(_ url: URL) -> Removed? {
        let removed: Removed? = queue.sync {
            guard let text = try? String(contentsOf: url, encoding: .utf8),
                  (try? FileManager.default.removeItem(at: url)) != nil else { return nil }
            return Removed(url: url, text: text)
        }
        if let removed { commit("Delete \(removed.id)") }
        return removed
    }

    /// Undoes `remove`.
    public func restore(_ r: Removed) {
        queue.sync { try? r.text.write(to: r.url, atomically: true, encoding: .utf8) }
        commit("Restore \(r.id)")
    }

    /// A new unique id: `2026-12-15-every-new-repo-starts`.
    public func newID(title: String, date: Date = Date()) -> String {
        let day = Self.dayFormatter.string(from: date)
        let base = "\(day)-\(Self.slug(title))"
        var id = base, n = 2
        while FileManager.default.fileExists(atPath: url(for: id).path) { id = "\(base)-\(n)"; n += 1 }
        return id
    }

    public static func slug(_ s: String, max: Int = 48) -> String {
        let lowered = s.lowercased().folding(options: .diacriticInsensitive, locale: nil)
        var out = "", dash = false
        for ch in lowered.unicodeScalars {
            if CharacterSet.alphanumerics.contains(ch), ch.isASCII {
                out.unicodeScalars.append(ch); dash = false
            } else if !dash, !out.isEmpty {
                out.append("-"); dash = true
            }
            if out.count >= max { break }
        }
        let trimmed = out.trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        return trimmed.isEmpty ? "item" : trimmed
    }

    public static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    // MARK: Git

    /// Batches writes into one commit a few seconds after the last change.
    public func commit(_ message: String) {
        gitQueue.async { [self] in
            pendingMessages.append(message)
            commitWork?.cancel()
            let work = DispatchWorkItem { [self] in
                let msgs = pendingMessages
                pendingMessages = []
                guard !msgs.isEmpty, let git = Shell.which("git") else { return }
                let title = msgs.count == 1 ? msgs[0] : "\(msgs.count) changes"
                let body = msgs.count == 1 ? [] : ["-m", msgs.prefix(30).joined(separator: "\n")]
                // The app and sift-mcp (Claude Code) may commit at the same moment: wait out the other's index.lock.
                for attempt in 0..<4 {
                    let add = Shell.run(git, ["add", "-A"], cwd: root)
                    let r = add.status == 0 ? Shell.run(git, ["-c", "user.name=Sift", "-c", "user.email=sift@localhost",
                                                              "commit", "-q", "-m", title] + body, cwd: root) : add
                    guard r.status != 0, (r.stderr + r.stdout).contains("index.lock"), attempt < 3 else { break }
                    Thread.sleep(forTimeInterval: 0.5)
                }
            }
            commitWork = work
            gitQueue.asyncAfter(deadline: .now() + 3, execute: work)
        }
    }

    /// Commits everything now as one commit with this message, after any batched changes: a point to revert to.
    public func commitNowAs(_ message: String, allowEmpty: Bool = false) {
        gitQueue.sync {
            // Batched changes go into this commit too.
            commitWork?.cancel()
            commitWork = nil
            pendingMessages = []
            guard let git = Shell.which("git") else { return }
            _ = Shell.run(git, ["add", "-A"], cwd: root)
            _ = Shell.run(git, ["-c", "user.name=Sift", "-c", "user.email=sift@localhost", "commit", "-q", "-m", message]
                          + (allowEmpty ? ["--allow-empty"] : []), cwd: root)
        }
    }

    /// Commits pending changes now instead of a few seconds later (sift-mcp, which may be stopped any moment).
    public func commitNow() {
        gitQueue.sync {
            guard let work = commitWork, !work.isCancelled else { return }
            // perform() first: a cancelled work item no longer runs. Cancelling then stops the delayed run.
            work.perform()
            work.cancel()
            commitWork = nil
        }
    }

    static let readmeTries = """
    - `status`: new (not sorted yet), sorted (untried), triage (waiting for you), done (works), dropped (ruled out)
    - `tries`: every try, oldest first, each "date result words": the date is 2024, 2024-02, 2024-02-18 or ?, the
      result works, no or skip (dropped without trying)
    - `outcome`: the words of the latest verdict, for a no its reason; `now`: what is true today; `changed`: the Items
      or links that say so; `never: true`: a no that never comes back
    """

    static let readme = """
    # Sift library

    One markdown file per Item in `items/`, written by the Sift app. Frontmatter fields:

    - `kind`: post, article, repo, video, prompt, skill, docs, problem, idea, link, thing (from life)
    - `intent`: the id of one Intent in `intents/` (empty until sorted)
    \(readmeTries)
    - `source`: x, web, github, you
    - `why`, `summary`, `next`, `command` (always confirm before running), `scope_guard`
    - `do`: the next step as a short title, verb first; `minutes`: about how long it takes
    - `confidence`, `alt`, `unsure`: the sorter's certainty and second guess
    - `story`: the Story a news Item belongs to (`stories/<id>.md`)
    - `project`: the folder (`~/path`) or GitHub repo (`owner/repo`) it is about
    - `created`, `sorted`, `touched`, `started`, `done` (the latest verdict): ISO 8601 dates

    Intents live in `intents/<id>.md`: `name`, `icon` (an SF Symbol name or one emoji), `color`, `left` (stay,
    ask <days>, expire <days>), `order`, then what goes here and, under `## Start`, what Claude does when you start
    one. An Intent without a Start text holds things you keep, not things you do.

    Briefs live in `briefs/`; `kind` names the Recipe each was written from. Recipes live in `recipes/<id>.md`:
    `name`, `from` (Intent ids), `days` (leave out for any time), `every` (sunday to saturday, day,
    never), `order` (first one fills Today), then the instructions. Conversations with Claude are in `chats/`.
    Settings are in `settings.json`. Deleting an Item in the app removes its file; git keeps every version.
    """
}
