import Foundation
import SiftCore

// sift-mcp: Sift's MCP server for Claude Code (ADR 0004). Newline-delimited JSON-RPC over stdio.
// Writes go through the app's own Capture and Library code and are committed before each reply; the app
// mirrors them via FSEvents and sorts new Items itself. Only JSON-RPC goes to stdout; logs go to stderr.

// Its own Library instance, so Capture never starts a second Sorter here (it only does for `Library.shared`).
let lib = Library(root: Library.shared.root)
// Claude Code may close the pipe first; a write must not kill the process.
signal(SIGPIPE, SIG_IGN)
/// Link fetches still running, so stdin EOF can wait for them before the last commit.
let fetches = DispatchGroup()
let version = "2.0.0"
let protocols = ["2025-11-25", "2025-06-18", "2025-03-26", "2024-11-05"]

struct ToolError: Error { let message: String }

// MARK: Output

let iso: ISO8601DateFormatter = {
    let f = ISO8601DateFormatter()
    f.formatOptions = [.withInternetDateTime]
    return f
}()

func json(_ obj: Any) -> String {
    let data = (try? JSONSerialization.data(withJSONObject: obj, options: [.sortedKeys, .withoutEscapingSlashes])) ?? Data("{}".utf8)
    return String(decoding: data, as: UTF8.self)
}

func send(_ obj: [String: Any]) {
    FileHandle.standardOutput.write(Data((json(obj) + "\n").utf8))
}

func log(_ s: String) { FileHandle.standardError.write(Data("sift-mcp: \(s)\n".utf8)) }

/// The short form of an Item, as lists show it. `state` is what it is to the user; the file's own status words stay inside.
func card(_ i: Item) -> [String: Any] {
    var d: [String: Any] = ["id": i.id, "title": i.title, "kind": i.kind.rawValue, "state": i.state.rawValue,
                            "source": i.source.rawValue, "created": iso.string(from: i.created)]
    if let v = i.intent { d["intent"] = v }
    if let v = i.url { d["url"] = v }
    if !i.why.isEmpty { d["why"] = i.why }
    if !i.next.isEmpty { d["next"] = i.next }
    if !i.step.isEmpty { d["do"] = i.step }
    if let v = i.minutes { d["minutes"] = v }
    if let v = i.started { d["started"] = iso.string(from: v) }
    if let v = i.outcome { d[i.state == .no || i.state == .never ? "reason" : "outcome"] = v }
    if !i.tries.isEmpty, !i.isUnread { d["tries"] = i.tryCount }
    if let v = i.ruledOutOn { d["ruled_out"] = v.raw }
    if i.state == .no {
        d["ready"] = i.isReady()
        if !i.isReady(), let v = i.readyOn { d["ready_on"] = String(Library.dayFormatter.string(from: v).prefix(7)) }
        if !i.now.isEmpty { d["now"] = i.now }
        if !i.changed.isEmpty { d["changed"] = i.changed }
        if i.isRetesting { d["retest_under_way"] = true }
    }
    if let v = i.project { d["project"] = v.id }
    if let v = i.unsure { d["unsure"] = v }
    if let v = i.alt { d["alt"] = v }
    return d
}

/// Everything in an Item, body cut at 6000 characters.
func full(_ i: Item) -> [String: Any] {
    var d = card(i)
    if !i.summary.isEmpty { d["summary"] = i.summary }
    if let v = i.command { d["command"] = v }
    if let v = i.scopeGuard { d["scope_guard"] = v }
    if let v = i.author { d["author"] = v }
    if let v = i.story { d["story"] = v }
    if let v = i.confidence, v.isFinite { d["confidence"] = (v * 100).rounded() / 100 }
    if !i.tags.isEmpty { d["tags"] = i.tags }
    if !i.related.isEmpty { d["related"] = i.related }
    if !i.tries.isEmpty { d["log"] = i.tries }
    for (k, v) in [("sorted", i.sorted), ("touched", i.touched), ("verdict", i.doneAt)] {
        if let v { d[k] = iso.string(from: v) }
    }
    d["file"] = lib.url(for: i.id).path
    if !i.body.isEmpty {
        d["body"] = i.body.count > 6000 ? String(i.body.prefix(6000)) + "\n[… cut; read the file for the rest]" : i.body
    }
    return d
}

// MARK: Arguments

func string(_ a: [String: Any], _ k: String) -> String? {
    (a[k] as? String).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.flatMap { $0.isEmpty ? nil : $0 }
}

func item(_ a: [String: Any]) throws -> Item {
    guard var id = string(a, "id") else { throw ToolError(message: "Give the Item's id (from find_items or list_triage).") }
    if id.hasSuffix(".md") { id = String(id.dropLast(3)) }
    id = (id as NSString).lastPathComponent
    guard let it = lib.load(id) else { throw ToolError(message: "No Item with id \"\(id)\". Look it up with find_items.") }
    return it
}

/// The Intents as the user has them now (files can change while Claude Code runs).
func intents() -> [Intent] { lib.loadIntents() }

func intent(_ a: [String: Any]) throws -> String {
    let all = intents()
    guard let s = string(a, "intent").map(Frontmatter.intentID), all.contains(where: { $0.id == s }) else {
        throw ToolError(message: "intent must be one of \(all.map(\.id).joined(separator: ", ")). list_intents says what goes in each.")
    }
    return s
}

/// An Intent as list_intents shows it.
func intentCard(_ i: Intent, items: [Item]) -> [String: Any] {
    var d: [String: Any] = ["id": i.id, "name": i.name, "icon": i.icon, "color": i.color.rawValue, "left": i.left.raw,
                            "about": i.about, "can_start": i.canStart,
                            "open_items": items.filter { $0.intent == i.id && ($0.status == .untried || $0.status == .new) }.count]
    if i.canStart { d["start"] = i.start }
    return d
}

func appRunning() -> Bool { Shell.run("/usr/bin/pgrep", ["-xq", "Sift"]).status == 0 }

// MARK: Tools

let idProp: [String: Any] = ["type": "string", "description": "The Item's id, e.g. 2026-12-15-github-mattpocock-skills"]

/// Every list the app can show. Briefs are the user's Recipes, so they differ per library.
func sections() -> [String] { ["month", "untried", "works", "out", "triage"] + intents().map(\.id) + lib.loadRecipes().map(\.id) + [Brief.project, "settings"] }

/// The tool list, built when asked, so Intent ids in it are the user's current ones.
let findStates = ["open", "new", "untried", "triage", "works", "no", "never", "all"]

func tools() -> [[String: Any]] {
let ids = intents().map(\.id)
let idsText = ids.joined(separator: ", ")
return [
    [
        "name": "save_item",
        "title": "Save to Sift",
        "description": "Save a link, a Problem, an Idea or a no to Sift as a new Item, the same way the Share menu and ⌥Space do. A URL in `text` becomes a link Item (title fetched from the web); otherwise the text is saved as the user's own Idea, or Problem with kind problem. Kind no is something they once ruled out (a tool, a channel, a skill, a way of working): it goes to Ruled out and comes back to be tried again after a while; give tries, when and reason when the user said them, never a guess, and Sift reads the rest from the text. Saving a link already in Sift returns that Item; a link they ruled out is then ready to try again. The Sift app sorts new Items into an Intent about a minute later; a Problem or Idea goes to the problems or ideas Intent at once.",
        "inputSchema": ["type": "object", "properties": [
            "text": ["type": "string", "description": "A URL, or the user's own words for a Problem, Idea or no"],
            "kind": ["type": "string", "enum": ["problem", "idea", "no"], "description": "Save the text as the user's own Problem, Idea or no, even if it holds a URL"],
            "tries": ["type": "integer", "minimum": 0, "maximum": 20, "description": "Kind no: how many times they tried it; 0 for never tried"],
            "when": ["type": "string", "description": "Kind no: when they ruled it out, only as exact as they said: 2024, 2024-02 or 2024-02-18"],
            "reason": ["type": "string", "description": "Kind no: why, in their words, one line"],
            "note": ["type": "string", "description": "Why the user saved a link, kept above the fetched text"],
            "project": ["type": "string", "description": "What it is about, only when the user says so: a folder path or a GitHub repo (owner/repo or its link)"],
        ], "required": ["text"]],
        "annotations": ["readOnlyHint": false, "destructiveHint": false, "idempotentHint": false, "openWorldHint": true],
    ],
    [
        "name": "find_items",
        "title": "Find in Sift",
        "description": "Find saved Items by words (title, why, tags, summary, URL, author, fetched text), best match first. Leave out `query` to list the newest. By default only open Items (new, untried, in Triage); set state for the others: works (tried, worth it), no (ruled out, with reason, tries and whether it is ready to try again), never (ruled out for good: never suggest trying it).",
        "inputSchema": ["type": "object", "properties": [
            "query": ["type": "string", "description": "Words that must all appear, e.g. \"swiftui glass\""],
            "intent": ["type": "string", "enum": ids],
            "kind": ["type": "string", "enum": Kind.allCases.map(\.rawValue)],
            "state": ["type": "string", "enum": findStates, "default": "open"],
            "limit": ["type": "integer", "minimum": 1, "maximum": 50, "default": 10],
        ]],
        "annotations": ["readOnlyHint": true, "openWorldHint": false],
    ],
    [
        "name": "get_item",
        "title": "Read a Sift Item",
        "description": "Everything about one Item: summary, next step, command (never run it without the user's confirmation), Scope Guard, tags, every try with its date and words (log), dates, file path and fetched text.",
        "inputSchema": ["type": "object", "properties": ["id": idProp], "required": ["id"]],
        "annotations": ["readOnlyHint": true, "openWorldHint": false],
    ],
    [
        "name": "set_intent",
        "title": "Set Intent",
        "description": "Set or change an Item's Intent (\(idsText); list_intents says what goes in each). Same as choosing it in Triage: the Item leaves Triage, counts as confirmed by the user, and one that works or was ruled out is untried again (its tries stay). Not on a thing from life (kind thing): it has no Intent. On an Item not sorted yet, Sift keeps this Intent when it sorts.",
        "inputSchema": ["type": "object", "properties": ["id": idProp, "intent": ["type": "string", "enum": ids]],
                        "required": ["id", "intent"]],
        "annotations": ["readOnlyHint": false, "destructiveHint": false, "idempotentHint": true, "openWorldHint": false],
    ],
    [
        "name": "edit_item",
        "title": "Edit an Item",
        "description": "Change an Item's words, only when the user asks: title, why (why it matters to them), next (the next step), do (that step as a short title), minutes, outcome (what came of it, or a no's reason), when (the date of a no), command, tags, or note (their own words on a Problem, Idea or thing from life; links have none). Only the fields given change; an empty command or outcome removes it, minutes 0 removes it, tags replace the list. Not on an Item Sift is still sorting (status new).",
        "inputSchema": ["type": "object", "properties": [
            "id": idProp,
            "title": ["type": "string"],
            "why": ["type": "string"],
            "next": ["type": "string"],
            "do": ["type": "string", "description": "The next step as a title, verb first, at most 8 words"],
            "minutes": ["type": "integer", "enum": [0] + Sorter.minuteSteps],
            "outcome": ["type": "string", "description": "One line on what came of it; for a no, its reason"],
            "when": ["type": "string", "description": "When the no was given: 2024, 2024-02 or 2024-02-18; ? for unknown"],
            "command": ["type": "string", "description": "Shown to the user and confirmed before it runs; empty removes it"],
            "tags": ["type": "array", "items": ["type": "string"]],
            "note": ["type": "string", "description": "The user's own words on a Problem, Idea or thing from life"],
        ], "required": ["id"]],
        "annotations": ["readOnlyHint": false, "destructiveHint": false, "idempotentHint": true, "openWorldHint": false],
    ],
    [
        "name": "record_verdict",
        "title": "Record how it went",
        "description": "How a try ended, with one line on what happened in the user's words. works: tried and worth it. no: tried and not worth it; Sift keeps the date and reason and brings it back after a while. skip: dropped without trying (no more interest); after three months it may come back too. never: trying it again risks something serious; only when the user says never (tried: true when they just tried it). For something to read, works and no mean worth it and not. Items in an Intent without a start text (list_intents, can_start) are kept, not tried: ask first. Record works or no when the user says how it went, or after the last step; never guess the verdict.",
        "inputSchema": ["type": "object", "properties": [
            "id": idProp,
            "verdict": ["type": "string", "enum": Verdict.allCases.map(\.rawValue)],
            "words": ["type": "string", "description": "What happened, or why not: one plain line (\"Two names wrong in a five-minute clip\")"],
            "tried": ["type": "boolean", "default": false, "description": "Only with never: true when they really tried it now, so it counts as a try. works and no always do."],
        ], "required": ["id", "verdict"]],
        "annotations": ["readOnlyHint": false, "destructiveHint": false, "idempotentHint": false, "openWorldHint": false],
    ],
    [
        "name": "list_triage",
        "title": "Show Triage",
        "description": "Items waiting in Triage, oldest first. `intent` is Sift's guess, `alt` its second guess, `unsure` why it asks. Confirm or change each with set_intent, or drop it with record_verdict skip.",
        "inputSchema": ["type": "object", "properties": [:]],
        "annotations": ["readOnlyHint": true, "openWorldHint": false],
    ],
    [
        "name": "list_intents",
        "title": "List Intents",
        "description": "The user's Intents in their order: id, name, icon, colour, what goes there (about), what Claude does when they start one (start), what happens to Items left alone (left), and how many open Items each holds. Intents without a start text hold things to keep, not do.",
        "inputSchema": ["type": "object", "properties": [:]],
        "annotations": ["readOnlyHint": true, "openWorldHint": false],
    ],
    [
        "name": "save_intent",
        "title": "Make or change an Intent",
        "description": "Create an Intent, or change one (give its id), only when the user asks. name, icon (an SF Symbol name or one emoji), color, about (what goes here; Sift sorts by it), start (what Claude does when they start one; empty for a list of things to keep), left (stay, ask <days>, or expire <days>). Only the fields given change.",
        "inputSchema": ["type": "object", "properties": [
            "id": ["type": "string", "description": "An existing Intent's id, to change it. Leave out to create one."],
            "name": ["type": "string"],
            "icon": ["type": "string"],
            "color": ["type": "string", "enum": IntentColor.allCases.map(\.rawValue)],
            "about": ["type": "string"],
            "start": ["type": "string"],
            "left": ["type": "string", "description": "stay, ask 30, ask 60, ask 90, expire 7 or expire 30"],
        ]],
        "annotations": ["readOnlyHint": false, "destructiveHint": false, "idempotentHint": false, "openWorldHint": false],
    ],
    [
        "name": "this_month",
        "title": "This month",
        "description": "What the user's This month page shows: the one thing they ruled out that is worth trying again now (retest: its reason, tries, what is true today, and how to run it), whether it was answered already, or the next no and its month when none is ready; and up to three untried Items to start (first_tries). Something ruled out for good is never offered; a retest that was tried and ended in never stays as the month's answer.",
        "inputSchema": ["type": "object", "properties": [:]],
        "annotations": ["readOnlyHint": true, "openWorldHint": false],
    ],
    [
        "name": "open_in_app",
        "title": "Open in Sift",
        "description": "Show an Item, or a list, in the Sift app's main window. Give `id` for one Item, or `section` for a list or Brief.",
        "inputSchema": ["type": "object", "properties": [
            "id": idProp,
            "section": ["type": "string", "description": "One of: \(sections().joined(separator: ", "))"],
        ]],
        "annotations": ["readOnlyHint": true, "openWorldHint": false],
    ],
]
}

func call(_ name: String, _ a: [String: Any]) throws -> Any {
    switch name {
    case "save_item":
        guard let text = string(a, "text") else { throw ToolError(message: "Give the link or the words to save.") }
        if string(a, "kind") == "no" {
            let reason = string(a, "reason") ?? ""
            let when = try string(a, "when").map { w in
                guard let d = LooseDate(typed: w) else { throw ToolError(message: "when must be a past date: 2024, 2024-02 or 2024-02-18.") }
                return d
            }
            var tries: [Try] = []
            if let n = a["tries"] as? Int {
                tries = (0..<max(0, min(n, 20) - 1)).map { _ in Try(date: nil, result: .no) }
                    + [Try(date: when, result: n > 0 ? .no : .skip, words: reason)]
            } else if let when { tries = [Try(date: when, result: .no, words: reason)] }
            let saved = Capture.no(text, tries: tries, reason: reason, in: lib)
            lib.commitNow()
            var r = card(saved)
            r["file"] = lib.url(for: saved.id).path
            r["note"] = appRunning() ? "Sift reads the rest from the text in a moment." : "Sift is not running; it reads the rest from the text when the app opens."
            return r
        }
        let kind = string(a, "kind").flatMap(Kind.init(rawValue:)).flatMap { $0 == .problem || $0 == .idea ? $0 : nil }
        let project = try string(a, "project").map { p in
            guard let v = Project(p) else { throw ToolError(message: "project must be a folder path or a GitHub repo (owner/repo).") }
            return v
        }
        var saved: Item
        var already = false
        var reopened = false
        if kind == nil, let url = Fetcher.firstURL(in: text) {
            if let before = lib.find(url: Fetcher.normalize(url)) {
                already = true
                reopened = before.state == .expired || before.state == .gone
                saved = Capture.link(url, note: string(a, "note") ?? text, project: project, in: lib)
            } else {
                // Wait for the fetch (bounded), so the reply carries the real title.
                let fetched = DispatchSemaphore(value: 0)
                fetches.enter()
                saved = Capture.link(url, note: string(a, "note") ?? text, project: project, in: lib) { _ in fetched.signal(); fetches.leave() }
                _ = fetched.wait(timeout: .now() + 25)
                saved = lib.load(saved.id) ?? saved
            }
        } else {
            saved = Capture.own(text, kind: kind ?? .idea, project: project, in: lib)
        }
        lib.commitNow()
        var r = card(saved)
        r["file"] = lib.url(for: saved.id).path
        r["library"] = lib.root.path
        if already { r["already_saved"] = true }
        if reopened { r["reopened"] = true }
        switch saved.state {
        case .no: r["note"] = "They ruled this out\(saved.ruledOutOn.map { " in \($0.title)" } ?? ""). It is ready to try again; Sift reads the page once more for what changed."
        case .never: r["note"] = "They ruled this out for good. Nothing changed; do not suggest trying it."
        case .works: r["note"] = "It already works for them\(saved.doneAt.map { ", since \(Library.dayFormatter.string(from: $0))" } ?? ""). Nothing changed."
        default: break
        }
        if saved.status == .new {
            r["note"] = appRunning() ? "Sift sorts it into an Intent in about a minute."
                : "Sift is not running; it sorts this Item into an Intent when the app opens."
        }
        return r

    case "find_items":
        let state = string(a, "state") ?? "open"
        guard findStates.contains(state) else { throw ToolError(message: "state must be one of \(findStates.joined(separator: ", ")).") }
        let intent = try string(a, "intent").map { _ in try intent(a) }
        let kind = try string(a, "kind").map { k in
            guard let v = Kind(rawValue: k) else { throw ToolError(message: "Unknown kind \(k).") }
            return v
        }
        let limit = min(max((a["limit"] as? Int) ?? 10, 1), 50)
        let pool = lib.loadAll().filter { i in
            (state == "all" || (state == "open" ? i.isOpen : i.state.rawValue == state))
                && (intent == nil || i.intent == intent) && (kind == nil || i.kind == kind)
        }
        let found = lib.search(string(a, "query") ?? "", in: pool)
        return ["count": found.count, "items": found.prefix(limit).map(card)]

    case "get_item":
        return full(try item(a))

    case "set_intent":
        let it = try item(a)
        let to = try intent(a)
        guard it.kind != .thing else { throw ToolError(message: "A thing from life has no Intent. To try it again, start a retest in Sift; how it went goes in with record_verdict.") }
        let r = lib.accept(it, as: to)
        lib.commitNow()
        var d = card(r)
        d["was"] = [it.intent ?? "none", it.state.rawValue].joined(separator: ", ")
        return d

    case "edit_item":
        let it = try item(a)
        guard it.status != .new else { throw ToolError(message: "Sift is still sorting this Item; edit it once it is sorted.") }
        let change = ItemEdit(title: a["title"] as? String, why: a["why"] as? String, next: a["next"] as? String,
                              step: a["do"] as? String, minutes: a["minutes"] as? Int, outcome: a["outcome"] as? String,
                              when: it.status == .ruledOut ? a["when"] as? String : nil,
                              command: a["command"] as? String, tags: a["tags"] as? [String],
                              note: it.kind.isOwn ? a["note"] as? String : nil)
        if a["note"] != nil, !it.kind.isOwn { throw ToolError(message: "Only a Problem, an Idea or a thing from life has a note; this Item is a \(it.kind.rawValue).") }
        if let w = string(a, "when"), w != "?", LooseDate(typed: w) == nil { throw ToolError(message: "when must be a past date: 2024, 2024-02 or 2024-02-18, or ? for unknown.") }
        if a["when"] != nil, it.status != .ruledOut { throw ToolError(message: "when is the date of a no; this Item is \(it.state.rawValue).") }
        guard !change.isEmpty else { throw ToolError(message: "Give at least one of title, why, next, do, minutes, outcome, when, command, tags, note.") }
        let r = lib.edit(it, change)
        lib.commitNow()
        return full(r)

    case "record_verdict":
        guard let v = string(a, "verdict").flatMap(Verdict.init(rawValue:)) else { throw ToolError(message: "verdict must be works, no, never or skip.") }
        let it = try item(a)
        let tried = v == .never && a["tried"] as? Bool == true
        if it.state == .no, v == .works || v == .no || tried || it.isRetesting, !appRunning() {
            // While the app is closed nobody else writes the month: this retest is its one, not followed by a second.
            let just = Date().addingTimeInterval(-60), all = lib.loadAll()
            var month = Month.load(in: lib).refreshed(items: all, now: just)
            if !all.contains(where: month.isAnswered) { month.choose(it.id, now: just); month.save(in: lib) }
        }
        let r = lib.record(it, v, words: string(a, "words"), tried: tried)
        lib.commitNow()
        return card(r)

    case "list_triage":
        let waiting = lib.triage()
        return ["count": waiting.count, "items": waiting.map(card)]

    case "list_intents":
        let all = lib.loadAll()
        return ["intents": intents().map { intentCard($0, items: all) }]

    case "save_intent":
        // Only the app makes intents/ (with every starter, or by moving an older library): never one file alone.
        guard FileManager.default.fileExists(atPath: lib.intentsDir.path) else {
            throw ToolError(message: "Open the Sift app once first: it sets up the Intents for this library.")
        }
        let all = intents()
        var it: Intent
        if let id = string(a, "id") {
            guard let found = all.named(id) else { throw ToolError(message: "No Intent \"\(id)\". list_intents shows them.") }
            it = found
        } else {
            guard let name = string(a, "name") else { throw ToolError(message: "A new Intent needs a name.") }
            it = Intent(id: lib.newIntentID(name: name), name: name, icon: "circle", color: .gray,
                        order: (all.map(\.order).filter { $0 < Int.max }.max() ?? -1) + 1, about: "")
        }
        if let v = string(a, "name") { it.name = v }
        if let v = string(a, "icon") { it.icon = v }
        if let v = string(a, "color") {
            guard let c = IntentColor(rawValue: v.lowercased()) else { throw ToolError(message: "color must be one of \(IntentColor.allCases.map(\.rawValue).joined(separator: ", ")).") }
            it.color = c
        }
        if let v = a["about"] as? String { it.about = v }
        if let v = a["start"] as? String { it.start = v }
        if let v = string(a, "left") { it.left = Intent.Left(v) }
        lib.save(it)
        lib.commitNow()
        return intentCard(it, items: lib.loadAll())

    case "this_month":
        // The app keeps the month's and the day's file; this only reads them, brought up to date in memory.
        let all = lib.loadAll()
        let month = Month.load(in: lib).refreshed(items: all)
        let day = Today.load(in: lib).refreshed(items: all, intents: intents())
        var r: [String: Any] = ["month": month.month]
        r["first_tries"] = day.picks.compactMap { id in all.first { $0.id == id } }.filter { !$0.isAnswered(on: Date()) }.map(card)
        if let it = month.pick.flatMap({ id in all.first { $0.id == id } }) {
            r["retest"] = card(it)
            if month.isAnswered(by: it) { r["answered"] = true } else { r["how"] = Retest.start }
        } else if let n = Month.next(all), let on = n.readyOn {
            r["next"] = ["id": n.id, "title": n.title, "ready_on": String(Library.dayFormatter.string(from: on).prefix(7))]
        }
        return r

    case "open_in_app":
        var q: String
        var shown: String
        if string(a, "id") != nil {
            let it = try item(a)
            q = "item=\(it.id)"
            shown = it.home(in: Set(intents().map(\.id))).map { "Shown in \($0 == "triage" ? "Triage" : intents().title($0))." }
                ?? "Sift opened its page (\(it.state.rawValue))."
        } else {
            let s = string(a, "section") ?? "month"
            let known = sections()
            // The names of before 2.0 still open the page that took their place.
            guard known.contains(s) || ["today", "done"].contains(s) else { throw ToolError(message: "Unknown section \(s). Use one of: \(known.joined(separator: ", ")).") }
            q = "section=\(s)"
            shown = "Opened \(s)."
        }
        q = q.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? q
        let r = Shell.run("/usr/bin/open", ["sift://open?\(q)"])
        guard r.status == 0 else { throw ToolError(message: "Could not open Sift: \(r.stderr). Is Sift.app installed?") }
        return ["opened": true, "result": shown]

    default:
        throw ToolError(message: "Unknown tool \(name).")
    }
}

// MARK: JSON-RPC loop

func handle(_ msg: [String: Any]) {
    guard let method = msg["method"] as? String else { return }  // a response to us: nothing to do
    guard let id = msg["id"] else { return }                       // a notification
    let params = msg["params"] as? [String: Any] ?? [:]
    func reply(_ result: Any) { send(["jsonrpc": "2.0", "id": id, "result": result]) }
    func fail(_ code: Int, _ message: String) {
        send(["jsonrpc": "2.0", "id": id, "error": ["code": code, "message": message]])
    }
    switch method {
    case "initialize":
        let asked = params["protocolVersion"] as? String ?? ""
        reply([
            "protocolVersion": protocols.contains(asked) ? asked : protocols[0],
            "capabilities": ["tools": ["listChanged": false]],
            "serverInfo": ["name": "sift", "title": "Sift", "version": version],
            "instructions": "Sift is \(lib.loadSettings().who)'s personal AI inbox (\(lib.root.path)). Every Item has one Intent, the user's own list (list_intents: \(intents().map(\.id).joined(separator: ", "))); unsure ones wait in Triage. An Item is untried until a verdict: works, or a no that keeps its date and reason and comes back to be tried again (this_month), or never. When the user says how something went, record_verdict with one line in their words; when they tell you about something they once ruled out, offer to save it as a no. Use these tools rather than editing Item files by hand. Never run an Item's command without showing it and asking first.",
        ])
    case "ping":
        reply([String: Any]())
    case "tools/list":
        reply(["tools": tools()])
    case "tools/call":
        guard let name = params["name"] as? String else { return fail(-32602, "Missing tool name") }
        let args = params["arguments"] as? [String: Any] ?? [:]
        do {
            guard FileManager.default.fileExists(atPath: lib.items.path) else {
                throw ToolError(message: "No Sift library at \(lib.root.path). Open Sift once to create it, or set SIFT_LIBRARY.")
            }
            let out = try call(name, args)
            reply(["content": [["type": "text", "text": json(out)]], "isError": false])
        } catch let e as ToolError {
            reply(["content": [["type": "text", "text": e.message]], "isError": true])
        } catch {
            reply(["content": [["type": "text", "text": "\(error)"]], "isError": true])
        }
    default:
        fail(-32601, "Method not found: \(method)")
    }
}

while let line = readLine(strippingNewline: true) {
    guard !line.trimmingCharacters(in: .whitespaces).isEmpty else { continue }
    guard let obj = try? JSONSerialization.jsonObject(with: Data(line.utf8)) else {
        send(["jsonrpc": "2.0", "id": NSNull(), "error": ["code": -32700, "message": "Parse error"]])
        continue
    }
    if let batch = obj as? [[String: Any]] { batch.forEach(handle) } else if let msg = obj as? [String: Any] { handle(msg) }
}
// Claude Code closed stdin: let a slow link fetch land (bounded), then commit whatever is pending.
_ = fetches.wait(timeout: .now() + 20)
lib.commitNow()
