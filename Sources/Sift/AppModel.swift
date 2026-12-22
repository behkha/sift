import AppKit
import Foundation
import Observation
import SiftCore
import SwiftUI

/// The app's view of the library. Files on disk are the truth; this mirrors them
/// and reloads when anything (the app, Claude Code, git) changes `~/Sift/items`.
@MainActor
@Observable
final class AppModel {
    static let shared = AppModel()

    let library = Library.shared
    var items: [Item] = []
    var briefs: [Brief] = []
    /// What each Brief is made of, in sidebar order.
    var recipes: [Recipe] = []
    /// The user's Intents in their order (`intents/*.md`).
    var intents: [Intent] = []
    /// The New or Edit Intent sheet.
    var makingIntent: IntentDraft?
    /// The day's first tries, kept for the day.
    var today = Today()
    /// The month's one retest (ADR 0008).
    var month = Month()
    /// The no whose change is being looked up on the web right now.
    var lookingUp: String?
    /// The first day's page is being filled in: it stays until the user is done with it, not until the first line.
    var writingNoes = false
    /// The library has been read once: until then nothing is chosen (it would drop the day's and the month's picks).
    var loaded = false
    /// Bumped by ⌘K: the composer on the page takes the keyboard.
    var composerFocus = 0
    /// The project brief opened from an Item, and that Item (the way back); nil shows the newest brief.
    var openedBrief: (brief: String, item: String)?
    /// The Item that just got its verdict: its "What happened?" field takes the caret.
    var askingWords: String?
    /// What is typed there so far: leaving the page, another verdict or quitting keeps it.
    var words = ""
    /// The same for words being changed in place, on any other row or pane.
    var typing: (item: Item, text: String)?
    /// The latest verdict as it was written, for its Undo and its words.
    var given: Given?
    /// ⌘K arrived before the page's composer appeared.
    var composerFocusPending = false
    /// The library conversation shown over the page, when one is open.
    var libraryChat: ChatKey?
    /// An Item waiting for a folder before it opens in Claude Code: its page asks with the Project popover.
    var claudeCodeWaiting: String?
    /// The New or Edit Brief sheet.
    var editing: RecipeDraft?
    /// What just happened, while it can be undone.
    var undo: UndoNote?
    /// What the user types into its "Why not?", and whether the caret is there: the note waits for them.
    var whyNot = ""
    var whyNotFocused = false
    /// Bumped when words end with ↩, or "Why not?" ends with the caret in it: the page takes the keys back.
    var keysBack = 0
    /// Bumped when a Brief starts or finishes, so views re-read `Briefer.isWriting`.
    var briefTick = 0
    /// The Sorter's state file, mirrored so the sidebar and Triage redraw when sorting stops or resumes.
    var sorter = SorterState()
    /// The last failed write per kind of Brief.
    var briefFailures: [String: Claude.Failure] = [:]
    /// Bumped each time the menu bar Triage panel opens (a new pass: "1 of N").
    var panelOpens = 0
    /// What the main window shows.
    var section: Section? = .month {
        didSet {
            guard section != oldValue else { return }
            finishWords()
            // Ruled out shows the first day's page while it is empty; after "Later" it does not follow to This month.
            if section != .out, writingNoes, month.later { writingNoes = false; refreshMonth() }
        }
    }
    /// The Item whose own page lies over the section, and the list it came from (↑ ↓ go through it).
    var opened: Opened? {
        didSet { if opened != oldValue { finishWords() } }
    }
    /// The Intent chosen on Untried; nil: All.
    var chip: String?
    var settings = SiftSettings() {
        didSet { if settings.appearance != oldValue.appearance { applyAppearance() } }
    }
    private var stream: FSEventStreamRef?

    private init() {}

    func start() {
        library.prepare()
        settings = library.loadSettings()
        today = Today.load(in: library)
        month = Month.load(in: library)
        applyAppearance()
        reload()
        watch()
        Sorter.shared.onChange = { Task { @MainActor in AppModel.shared.sorter = Sorter.shared.state(); AppModel.shared.reload() } }
        Sorter.shared.maintain()
        // A login or limit note from a past run is stale at launch; the next run sets it again if still true.
        resumeSorting()
        Briefer.shared.onChange = { Task { @MainActor in AppModel.shared.briefTick += 1; AppModel.shared.reload() } }
        Briefer.shared.onFinish = { kind, failure in
            Task { @MainActor in AppModel.shared.briefFailures[kind] = failure }
        }
        Briefer.shared.writeDue()
        Sorter.shared.fillSteps()
        Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { _ in
            // A new day or month: new picks, even when no file changed overnight.
            Task { @MainActor in AppModel.shared.refreshToday(); AppModel.shared.refreshMonth() }
            Sorter.shared.maintain()
            Briefer.shared.writeDue()
            Sorter.shared.fillSteps()
            Sorter.shared.readNoes()
        }
    }

    /// Sorting stopped because Claude is missing or signed out: Settings shows what to do.
    var sorterNeedsSettings: Bool {
        let e = sorter.lastError ?? ""
        return e.contains("log in") || e.contains("not installed")
    }

    /// Sorter problems the user must act on, in one short line (login, usage limit).
    var sorterNote: String? {
        let s = sorter
        if let until = s.pausedUntil, until > Date() {
            return "Sorting paused until \(until.formatted(date: .omitted, time: .shortened))"
        }
        guard let e = s.lastError else { return nil }
        if e.contains("log in") { return "Sorting paused: Claude is signed out" }
        if e.contains("not installed") { return "Sorting needs Claude Code installed" }
        return "Sorting failed; retrying soon"
    }

    func resumeSorting() {
        Sorter.shared.resume()
        sorter = Sorter.shared.state()
    }

    private var reloading = false
    private var reloadAgain = false

    /// Re-reads the library off the main thread and applies the result on it.
    /// Calls that arrive while a read is running coalesce into one more read.
    func reload() {
        if reloading { reloadAgain = true; return }
        reloading = true
        let lib = library
        Task.detached(priority: .userInitiated) {
            let loaded = lib.loadAll().sorted { $0.created > $1.created }
            let b = lib.loadBriefs()
            let n = lib.loadIntents()
            let r = lib.loadRecipes(intents: n)
            let s = lib.loadSettings()
            await MainActor.run {
                let m = AppModel.shared
                if loaded != m.items {
                    // Items added outside the app (Claude Code, scripts) get sorted too.
                    if loaded.contains(where: { $0.status == .new }) { Sorter.shared.schedule() }
                    // A no written down, or saved again, outside the app is read too.
                    Sorter.shared.readNoes()
                    m.items = loaded
                }
                if n != m.intents { m.intents = n }
                m.loaded = true
                StatusItemController.shared.update(count: m.triage.count)
                m.refreshToday()
                m.refreshMonth()
                if b != m.briefs { m.briefs = b }
                if r != m.recipes { m.recipes = r }
                if s != m.settings { m.settings = s }
                m.reloading = false
                if m.reloadAgain { m.reloadAgain = false; m.reload() }
            }
        }
    }

    /// System / Light / Dark for every Sift window and panel.
    func applyAppearance() { NSApp.appearance = settings.appearance.nsAppearance }

    func item(_ id: String) -> Item? { items.first { $0.id == id } }

    /// The ids of the Intents that have a file.
    var intentIDs: Set<String> { Set(intents.map(\.id)) }

    func intent(_ id: String?) -> Intent? { intents.named(id) }

    /// Shows a page of the sidebar as a click there does: the list itself, not the Item last open over it.
    func go(_ s: Section) {
        libraryChat = nil
        openedBrief = nil
        opened = nil
        if s == .untried { chip = nil }
        section = s
    }

    /// The same by its `sift://open?section=` name: a page, an Intent's id (its chip on Untried) or a Brief's.
    func go(to name: String) {
        if let s = Section(name: name) { return go(s) }
        let id = Frontmatter.intentID(name)
        if intents.contains(where: { $0.id == id }) || library.loadIntents().contains(where: { $0.id == id }) {
            go(.untried)
            chip = id
        } else if name == Brief.project || library.loadRecipes().contains(where: { $0.id == name }) {
            go(.brief(name))
        } else { go(.month) }
    }

    /// Opens an Item's own page over the page it was clicked on; `list` is what ↑ and ↓ go through.
    func show(_ item: Item, in list: [Item]) { opened = Opened(id: item.id, list: list.map(\.id)) }

    /// Opens an Item from anywhere else (a link, chat, the menu bar), over the list that holds it.
    func reveal(_ id: String) {
        libraryChat = nil
        openedBrief = nil
        guard let item = library.load(id) else { go(.month); return }
        let s = home(of: item)
        section = s
        if s == .untried { chip = nil }
        opened = Opened(id: id, list: items(for: s).map(\.id))
        // Just written by another process: the mirror has it in a moment.
        if self.item(id) == nil { items.insert(item, at: 0) }
    }

    var openedItem: Item? { opened.flatMap { item($0.id) } }
    /// An Item's page or the library chat lies over the page.
    var isCovered: Bool { openedItem != nil || libraryChat != nil }

    /// ↑ and ↓ on an Item's page: the one before or after it in its list.
    func step(_ d: Int) {
        guard var o = opened else { return }
        let list = o.list.filter { item($0) != nil }
        guard let i = list.firstIndex(of: o.id), list.indices.contains(i + d) else { return }
        o.id = list[i + d]
        opened = o
    }

    /// The page that lists an Item.
    func home(of item: Item) -> Section {
        if item.needsTriage(intentIDs) { return .triage }
        return switch item.state {
        case .works: .works
        case .no, .never: .out
        case .untried, .new, .triage: .untried
        case .expired, .gone: .month
        }
    }

    func recipe(_ id: String) -> Recipe? { recipes.first { $0.id == id } }

    func latest(_ kind: String) -> Brief? { briefs.first { $0.kind == kind } }

    /// Writes an Item and updates the mirror at once.
    func save(_ item: Item, message: String? = nil) {
        library.save(item, message: message)
        mirror(item)
    }

    /// Updates the mirror at once for an Item just written. One deleted meanwhile is not put back.
    func mirror(_ item: Item) {
        if let i = items.firstIndex(where: { $0.id == item.id }) { items[i] = item }
    }

    /// Every Claude Code login on this Mac, plus the chosen one if its folder is gone.
    var claudeAccounts: [ClaudeAccount] {
        let all = ClaudeAccount.all()
        guard let dir = settings.claudeConfigDir, !all.contains(where: { $0.configDir == dir }) else { return all }
        return all + [claudeAccount(dir)]
    }

    private func claudeAccount(_ dir: String) -> ClaudeAccount {
        ClaudeAccount.all().first { $0.configDir == dir }
            ?? ClaudeAccount(configDir: dir, name: (dir as NSString).lastPathComponent)
    }

    /// Runs the AI jobs as another account from now on, and retries a pause the old account caused.
    func useClaudeAccount(_ dir: String?) {
        guard dir != settings.claudeConfigDir else { return }
        var s = settings
        s.claudeConfigDir = dir
        saveSettings(s)
        resumeSorting()
    }

    func saveSettings(_ s: SiftSettings) {
        // A conversation's process runs as one account and model: the next message starts a new one.
        if s.claudeConfigDir != settings.claudeConfigDir || s.job("chat") != settings.job("chat") || s.claudePath != settings.claudePath {
            ChatHub.shared.restartAll()
        }
        settings = s
        library.saveSettings(s)
        library.commit("SiftSettings")
    }

    // MARK: File watching

    private func watch() {
        var ctx = FSEventStreamContext(version: 0, info: Unmanaged.passUnretained(self).toOpaque(),
                                       retain: nil, release: nil, copyDescription: nil)
        let paths = [library.items.path, library.briefs.path, library.recipes.path, library.intentsDir.path, library.chats.path,
                     library.settingsURL.path] as CFArray
        stream = FSEventStreamCreate(nil, { _, info, _, _, _, _ in
            guard let info else { return }
            let model = Unmanaged<AppModel>.fromOpaque(info).takeUnretainedValue()
            DispatchQueue.main.async { model.reload() }
        }, &ctx, paths, FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 0.4,
            FSEventStreamCreateFlags(kFSEventStreamCreateFlagNoDefer | kFSEventStreamCreateFlagFileEvents))
        if let stream {
            FSEventStreamSetDispatchQueue(stream, .main)
            FSEventStreamStart(stream)
        }
    }
}

// MARK: Triage

extension AppModel {
    /// Items waiting in Triage, oldest first.
    var triage: [Item] { library.triage(in: items, intents: intents) }

    /// Confirms (or changes) the Intent. Also "keep" for a keep-or-drop Item.
    func accept(_ item: Item, as intent: String? = nil) {
        // An Intent with no file is not a choice: keep the guess only when it is real.
        let to = intent ?? (intentIDs.contains(item.intent ?? "") ? item.intent : item.alt.flatMap { intentIDs.contains($0) ? $0 : nil })
            ?? intents.first?.id
        keepTyped()
        mirror(library.accept(item, as: to))
    }

    func start(_ item: Item) { mirror(library.start(item)) }

    func edit(_ item: Item, _ change: ItemEdit) { written(library.edit(item, change)) }

    /// Words changed: the mirror shows them, and the Undo of a verdict just given takes its try back with them.
    func written(_ saved: Item) {
        mirror(saved)
        if given?.after.id == saved.id { given?.after.outcome = saved.outcome; given?.after.tries = saved.tries }
    }

    func touch(_ item: Item) { mirror(library.touch(item)) }
}

// MARK: Briefs, projects and deleting

/// What just happened, with Undo, at the foot of the window for a few seconds.
struct UndoNote: Identifiable {
    let id = UUID()
    let message: String
    /// Deletions this one Undo takes back.
    var count = 1
    /// A deletion, which a following deletion may join.
    var chains = true
    /// The Item just dropped without trying: its "Why not?" may be answered here.
    var whyNot: String?
    let undo: @MainActor () -> Void
}

/// A verdict just given: the Item as it was written, and whether the words that follow are for its latest try. Never on a
/// no that stood adds no try: the words of the last one stay as they are.
struct Given {
    var after: Item
    let keepsTry: Bool
}

/// An Item's own page and the list it was opened from.
struct Opened: Equatable {
    var id: String
    var list: [String]
}

extension AppModel {
    func save(_ recipe: Recipe) {
        library.save(recipe)
        if let i = recipes.firstIndex(where: { $0.id == recipe.id }) { recipes[i] = recipe } else { recipes.append(recipe) }
    }

    /// Drag in the sidebar.
    func moveRecipes(from: IndexSet, to: Int) {
        var list = recipes
        list.move(fromOffsets: from, toOffset: to)
        for i in list.indices where list[i].order != i { list[i].order = i; library.save(list[i]) }
        recipes = list
    }

    func newRecipe() { editing = RecipeDraft(recipe: Recipe.templates[0], isNew: true) }

    func delete(_ recipe: Recipe) {
        guard let removed = library.remove(library.url(recipe: recipe.id)) else { return }
        recipes.removeAll { $0.id == recipe.id }
        let shown = section == .brief(recipe.id)
        if shown { go(.month) }
        offerUndo("Deleted “\(recipe.name.isolated)”") {
            self.library.restore(removed)
            self.reload()
            if shown { self.recipes.append(recipe); self.recipes.sort { $0.order < $1.order }; self.section = .brief(recipe.id) }
        }
    }

    func setProject(_ item: Item, to project: Project?) { mirror(library.setProject(item, to: project)) }

    /// Deletes the Item's file; its own page closes.
    func delete(_ item: Item) {
        if opened?.id == item.id { opened = nil }
        guard let removed = remove(item) else { return }
        offerUndo("Deleted “\(item.title.isolated)”") {
            self.library.restoreItem(removed)
            self.reload()
        }
    }

    @discardableResult
    func remove(_ item: Item) -> Library.Removed? {
        guard let removed = library.delete(item) else { reload(); return nil }
        items.removeAll { $0.id == item.id }
        StatusItemController.shared.update(count: triage.count)
        return removed
    }

    /// `chain`: a deletion while another deletion's Undo still shows joins it ("Deleted 2"); other actions stand alone.
    func offerUndo(_ message: String, chain: Bool = true, whyNot: String? = nil, _ action: @escaping @MainActor () -> Void) {
        // The words typed for the one before belong to it.
        saveWhyNot()
        var note = UndoNote(message: message, chains: chain, whyNot: whyNot, undo: action)
        // Deleting again while Undo still shows: one Undo brings all of them back.
        if chain, let last = undo, last.chains {
            note = UndoNote(message: "Deleted \(last.count + 1)", count: last.count + 1, chains: true) { last.undo(); action() }
        }
        withAnimation(Motion.snappy(Self.reduceMotion)) { undo = note }
        AccessibilityNotification.Announcement(note.message).post()
        expire(note.id, after: 8)
    }

    /// A note leaves by itself, but never while its "Why not?" or "What happened?" is being answered.
    private func expire(_ id: UUID, after seconds: Double) {
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) {
            guard self.undo?.id == id else { return }
            let writing = self.askingWords != nil || (self.undo?.whyNot != nil && self.whyNotFocused)
            if writing { self.expire(id, after: 2) } else { self.closeNote() }
        }
    }

    func undoNote() {
        let note = undo
        whyNot = ""
        if whyNotFocused { keysBack += 1 }
        whyNotFocused = false
        withAnimation(Motion.smooth(Self.reduceMotion)) { undo = nil }
        note?.undo()
    }

    /// Takes the note away and keeps what was typed into it.
    func closeNote() {
        if whyNotFocused { keysBack += 1 }
        saveWhyNot()
        withAnimation(Motion.smooth(Self.reduceMotion)) { undo = nil }
    }

    func saveWhyNot() {
        let words = whyNot
        whyNot = ""
        whyNotFocused = false
        guard !words.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, let id = undo?.whyNot, let it = item(id) else { return }
        setWords(it, words)
    }

    static var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
}
