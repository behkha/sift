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
    /// What each Brief is made of, in sidebar order. The first one fills Today.
    var recipes: [Recipe] = []
    /// The user's Intents in their order (`intents/*.md`).
    var intents: [Intent] = []
    /// The New or Edit Intent sheet.
    var makingIntent: IntentDraft?
    /// Today's picks, kept for the day.
    var today = Today()
    /// The library has been read once: until then Today must not choose (it would drop the day's picks).
    var loaded = false
    /// Bumped by ⌘K: the composer on the page takes the keyboard.
    var composerFocus = 0
    /// The project brief opened from an Item, and that Item (the way back); nil shows the newest brief.
    var openedBrief: (brief: String, item: String)?
    /// The Item just marked Done whose "What came of it?" field takes the caret.
    var askingOutcome: String?
    /// ⌘K arrived before the page's composer appeared.
    var composerFocusPending = false
    /// The library conversation shown over the page, when one is open.
    var libraryChat: ChatKey?
    /// An Item waiting for a folder before it opens in Claude Code: its page asks with the Project popover.
    var claudeCodeWaiting: String?
    /// The New or Edit Brief sheet.
    var editing: RecipeDraft?
    /// The last deletion, while it can be undone from the window.
    var undo: UndoNote?
    /// Bumped when a Brief starts or finishes, so views re-read `Briefer.isWriting`.
    var briefTick = 0
    /// The Sorter's state file, mirrored so the sidebar and Triage redraw when sorting stops or resumes.
    var sorter = SorterState()
    /// The last failed write per kind of Brief.
    var briefFailures: [String: Claude.Failure] = [:]
    /// Bumped each time the menu bar Triage panel opens (a new pass: "1 of N").
    var panelOpens = 0
    /// What the main window shows.
    var section: Section? = .today
    /// The selected Item per list section.
    var selection: [Section: String] = [:]
    var settings = SiftSettings() {
        didSet { if settings.appearance != oldValue.appearance { applyAppearance() } }
    }
    private var stream: FSEventStreamRef?

    private init() {}

    func start() {
        library.prepare()
        settings = library.loadSettings()
        today = Today.load(in: library)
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
            // A new day: new picks, even when no file changed overnight.
            Task { @MainActor in AppModel.shared.refreshToday() }
            Sorter.shared.maintain()
            Briefer.shared.writeDue()
            Sorter.shared.fillSteps()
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
                    m.items = loaded
                }
                if n != m.intents { m.intents = n }
                m.loaded = true
                StatusItemController.shared.update(count: m.triage.count)
                m.refreshToday()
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

    /// Shows one Item in the list that holds it (`sift://open?item=<id>`, see `Item.home`); Today when no list does.
    func reveal(_ id: String) {
        libraryChat = nil
        openedBrief = nil
        guard let item = library.load(id) else { section = .today; return }
        // A finished Item opens on the Done page when it is listed there.
        let home = item.status == .done && doneItems.contains(where: { $0.id == id }) ? "done" : item.home(in: intentIDs)
        guard let s = home.flatMap({ section(named: $0) }) else { section = .today; return }
        selection[s] = id
        section = s
    }

    func recipe(_ id: String) -> Recipe? { recipes.first { $0.id == id } }

    /// A list or Brief by its `sift://open?section=` name.
    func section(named name: String) -> Section? {
        if let s = Section(name: name) { return s }
        let id = Frontmatter.intentID(name)
        if intents.contains(where: { $0.id == id }) || library.loadIntents().contains(where: { $0.id == id }) { return .intent(id) }
        return name == Brief.project || library.loadRecipes().contains { $0.id == name } ? .brief(name) : nil
    }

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
        mirror(library.accept(item, as: to))
    }

    /// Drops an Item. The file stays with status dropped; git keeps history.
    func drop(_ item: Item) { mirror(library.drop(item)) }

    func markDone(_ item: Item, outcome: String? = nil) { mirror(library.markDone(item, outcome: outcome)) }

    func start(_ item: Item) { mirror(library.start(item)) }

    func edit(_ item: Item, _ change: ItemEdit) { mirror(library.edit(item, change)) }

    func touch(_ item: Item) { mirror(library.touch(item)) }
}

// MARK: Briefs, projects and deleting

/// "Deleted …" with Undo, at the bottom of the window for a few seconds.
struct UndoNote: Identifiable {
    let id = UUID()
    let message: String
    /// Deletions this one Undo takes back.
    var count = 1
    /// A deletion, which a following deletion may join.
    var chains = true
    let undo: @MainActor () -> Void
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
        if shown { section = .today }
        offerUndo("Deleted “\(recipe.name)”") {
            self.library.restore(removed)
            self.reload()
            if shown { self.recipes.append(recipe); self.recipes.sort { $0.order < $1.order }; self.section = .brief(recipe.id) }
        }
    }

    func setProject(_ item: Item, to project: Project?) { mirror(library.setProject(item, to: project)) }

    /// Deletes the Item's file and moves the selection to its neighbour.
    func delete(_ item: Item) {
        for (s, id) in selection where id == item.id {
            let list = items(for: s)
            let i = list.firstIndex { $0.id == id } ?? 0
            selection[s] = (list.indices.contains(i + 1) ? list[i + 1] : i > 0 ? list[i - 1] : nil)?.id
        }
        guard let removed = remove(item) else { return }
        offerUndo("Deleted “\(item.title)”") {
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
    func offerUndo(_ message: String, chain: Bool = true, _ action: @escaping @MainActor () -> Void) {
        var note = UndoNote(message: message, chains: chain, undo: action)
        // Deleting again while Undo still shows: one Undo brings all of them back.
        if chain, let last = undo, last.chains {
            note = UndoNote(message: "Deleted \(last.count + 1)", count: last.count + 1, chains: true) { last.undo(); action() }
        }
        let reduce = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        withAnimation(Motion.snappy(reduce)) { undo = note }
        AccessibilityNotification.Announcement(note.message).post()
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) {
            if self.undo?.id == note.id { withAnimation(Motion.smooth(reduce)) { self.undo = nil } }
        }
    }
}
