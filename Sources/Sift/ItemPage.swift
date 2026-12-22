import AppKit
import SiftCore
import SwiftUI

/// An Item's own page (mockups "On its own" and "Something untried"), the same everywhere: back, its title and tools; a no
/// with its bar, Then and now; something untried with its summary and step; then the conversation, and at the foot the
/// verdicts over the composer. esc goes back, ↑ ↓ to the one before and after in the list it came from.
struct ItemPage: View {
    @Environment(AppModel.self) private var model
    let item: Item
    @LocalState private var confirmInstall = false
    @LocalState private var pickingProject = false
    /// Edit mode (docs/design/edit-options.html): the page turns into fields, Save writes once.
    @LocalState private var draft: Draft?
    /// The Item's words when editing began: only what the user changed since is saved.
    @LocalState private var original: Draft?
    @FocusState private var field: EditField?
    @FocusState private var focused: Bool
    @LocalState private var overPlace = false
    @LocalState private var keys = Keys()

    /// Key handlers keep the values they were made with, so they ask here whether the page is being edited.
    private final class Keys { var editing = false }

    private var conversation: Conversation { ChatHub.shared.conversation(for: .item(item.id)) }

    var body: some View {
        let chat = conversation
        VStack(spacing: 0) {
            // 14 to the blocks; the last 3 lie in the scrolling part, where a no's rings need them.
            top.padding(.horizontal, 24).padding(.top, 28).padding(.bottom, 11)
            ChatScroll(conversation: chat, startAtBottom: false) {
                VStack(alignment: .leading, spacing: 20) {
                    if let draft { editor(draft).column() } else {
                        let isNo = item.status == .ruledOut || item.lastNo != nil
                        if isNo { aNo } else { saved.column().padding(.top, 21) }
                        if !chat.entries.isEmpty || chat.streaming || chat.failure != nil { ConversationView(conversation: chat).column().padding(.top, isNo ? 14 : 0) }
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 170)
                .frame(maxWidth: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Palette.ground)
        .overlay(alignment: .bottom) {
            if draft == nil {
                ComposerDock(width: 680) {
                    VStack(alignment: .leading, spacing: 10) {
                        verdicts(chat)
                        Composer(hint: "Ask about this", conversation: chat) { chat.send($0) }
                    }
                }
            }
        }
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onKeyPress(.downArrow) { [keys] in if keys.editing || Typing.now { return .ignored }; AppModel.shared.step(1); return .handled }
        .onKeyPress(.upArrow) { [keys] in if keys.editing || Typing.now { return .ignored }; AppModel.shared.step(-1); return .handled }
        .onChange(of: draft == nil, initial: true) { keys.editing = draft != nil }
        .onChange(of: draft == nil) { if draft == nil { DispatchQueue.main.async { focused = true } } }
        .onChange(of: model.keysBack) { DispatchQueue.main.async { focused = true } }
        .contextMenu { if !chat.isEmpty { Button("Clear Conversation") { chat.clear() } } }
        // Open in Claude Code needs a folder: ask with the Project popover, then go on once one is set.
        .onChange(of: model.claudeCodeWaiting) { if model.claudeCodeWaiting == item.id { pickingProject = true } }
        .onChange(of: pickingProject) {
            guard !pickingProject, model.claudeCodeWaiting == item.id else { return }
            if case .folder? = model.library.load(item.id)?.project { model.openInClaudeCode(item) } else { model.claudeCodeWaiting = nil }
        }
        .background {
            Button("") { beginEditing() }.keyboardShortcut("e", modifiers: .command).hidden().disabled(!canEdit || draft != nil)
        }
        // Leaving the page (another Item, window closed) keeps what was typed, as Save would.
        .onDisappear { finishEditing() }
        .onAppear {
            if model.askingWords != item.id { focused = true }
            if item.status == .untried, Date().timeIntervalSince(item.touched ?? .distantPast) > 3600 { model.touch(item) }
        }
        .alert("Run this command?", isPresented: $confirmInstall) {
            Button("Run in Terminal") { runInTerminal(item.command ?? "") }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(item.command ?? "")
        }
    }

    // MARK: Title and tools

    private var top: some View {
        HStack(spacing: 12) {
            if draft == nil {
                DiscButton("chevron.left", "Back to \(model.section?.title ?? "This month")") { model.opened = nil }
                    .keyboardShortcut(.cancelAction)
                PageTitle(text: item.title, lines: 2).help(item.title).textSelection(.enabled)
            }
            Spacer(minLength: 8)
            if draft != nil {
                Pill("Cancel", .plain) { draft = nil }.keyboardShortcut(.cancelAction)
                Pill("Save", .commit) { finishEditing() }.keyboardShortcut(.return, modifiers: .command)
            } else {
                HStack(spacing: 6) {
                    if item.kind != .thing { answers }
                    if item.scopeGuard != nil || item.intent == "build" { ProjectBriefTool(item: item) }
                    DiscButton("folder", "Project") { pickingProject = true }
                        .popover(isPresented: $pickingProject, arrowEdge: .bottom) { ProjectPopover(item: item).environment(model) }
                    if canEdit { DiscButton("pencil", "Edit") { beginEditing() } }
                    DiscButton("trash", "Delete") { model.delete(item) }
                }
            }
        }
        .frame(height: draft == nil ? 40 : 44)
    }

    /// Another Intent, or an answer for something tried without Start.
    private var answers: some View {
        Menu {
            SwiftUI.Section("Move to") {
                ForEach(model.intents) { i in
                    Button(i.name) { model.accept(item, as: i.id) }.disabled(i.id == item.intent && item.status == .untried)
                }
            }
            if item.isOpen, item.status != .new {
                if canStart {
                    SwiftUI.Section("Tried already") {
                        Button(label(.works)) { model.give(item, .works, tried: true) }
                        Button(label(.no)) { model.give(item, .no, tried: true) }
                        Button(label(.never)) { model.give(item, .never, tried: true) }
                    }
                }
                Button("Drop") { model.drop(item) }
            }
        } label: { Disc(symbol: "arrow.left.arrow.right") }
            .menuStyle(.button)
            .menuIndicator(.hidden)
            .buttonStyle(.plain)
            .fixedSize()
            .help("Move or answer")
            .accessibilityLabel("Move or answer")
    }

    // MARK: A no

    @ViewBuilder
    private var aNo: some View {
        VStack(alignment: .leading, spacing: 14) {
            if item.status == .ruledOut { CoolStrip(item: item, rings: true) }
            ThenNow(item: item, mini: true)
        }
        .padding(.top, item.status == .ruledOut ? 0 : 3)
        if item.url != nil || !item.summary.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                about
                if !item.summary.isEmpty { Text(item.summary).font(.serif(17)).lineSpacing(5).foregroundStyle(Palette.ink2).textSelection(.enabled).direction(of: item.summary) }
            }
            .column()
        }
    }

    // MARK: Something saved

    @ViewBuilder
    private var saved: some View {
        VStack(alignment: .leading, spacing: 18) {
            about
            let lead = item.summary.isEmpty ? item.why : item.summary
            if !lead.isEmpty {
                Text(lead)
                    .font(.serif(lead.count > 260 ? 19 : 24)).lineSpacing(6)
                    .foregroundStyle(Palette.ink)
                    .textSelection(.enabled)
                    .direction(of: lead)
            } else if item.status == .new {
                Text("Sorting").font(.serif(24)).foregroundStyle(Palette.ink3)
            }
            if item.kind.isOwn, !item.body.isEmpty, item.body != item.summary {
                Text(item.body).font(.serif(17)).lineSpacing(5).foregroundStyle(Palette.ink2).textSelection(.enabled).direction(of: item.body)
            }
            if item.status == .triage {
                VStack(alignment: .leading, spacing: 10) {
                    if let u = item.unsure { Text(u).font(.system(size: 14)).foregroundStyle(Palette.ink2) }
                    IntentTiles(item: item) { model.accept(item, as: $0) }
                }
            }
            if item.status == .works {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Works since \((item.doneAt ?? item.created).longDay)").font(.system(size: 13)).foregroundStyle(Palette.ink3)
                    if model.askingWords != item.id { WordsField(item: item, prompt: "What came of it?", size: 24, color: Palette.ink, lines: 4) }
                }
                .padding(.horizontal, 24).padding(.top, 18).padding(.bottom, 20)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Palette.block, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            } else { stepBlock }
            if let g = item.scopeGuard { Text(g).font(.system(size: 15)).lineSpacing(3).foregroundStyle(Palette.ink2).textSelection(.enabled) }
            answersNoes
            goesWith
            if item.summary.isEmpty, !item.body.isEmpty, !item.kind.isOwn {
                Text(item.body.prefix(1200)).font(.serif(17)).lineSpacing(5).foregroundStyle(Palette.ink2).textSelection(.enabled)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Its Intent, where it came from, when it was saved, its Project.
    private var about: some View {
        HStack(spacing: 4) {
            if let i = model.intent(item.intent) { IntentGlyph(icon: i.icon, size: 14).padding(.trailing, 4).accessibilityHidden(true) }
            if let name = item.intent.map({ model.intents.title($0) }) ?? (item.status == .ruledOut || item.kind == .thing ? nil : item.kind.title) { Text(name); Text("·").accessibilityHidden(true) }
            if let place = item.displayURL ?? item.author {
                if item.url != nil {
                    Button { openSource() } label: { Text(place).underline(overPlace).lineLimit(1).truncationMode(.middle) }.buttonStyle(.plain).onHover { overPlace = $0 }
                } else { Text(place) }
                Text("·").accessibilityHidden(true)
            }
            Text("\(item.source == .you ? "noted" : "saved") \(item.created.longDay)").fixedSize()
            if let p = item.project { Text("·").accessibilityHidden(true); projectMenu(p) }
        }
        .font(.system(size: 13))
        .foregroundStyle(Palette.ink3)
        .lineLimit(1)
    }

    /// The step, its details and its command on one block; Start is the filled one.
    @ViewBuilder
    private var stepBlock: some View {
        let stepped = !item.step.isEmpty || !item.next.isEmpty
        if !stepped, item.command == nil, !showsStart {
            // Only a page to open: no block around one button. In Triage the suggestion is the filled one.
            if item.url != nil { Pill("Open", item.status == .triage ? .block : .commit) { openSource() } }
        } else {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        if stepped { Text(item.step.isEmpty ? item.next : item.step).font(.system(size: 17, weight: .medium)).foregroundStyle(Palette.ink).fixedSize(horizontal: false, vertical: true) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if item.command != nil { Pill("Install…", .inset) { confirmInstall = true } }
                    if item.url != nil { Pill("Open", showsStart || item.status == .triage ? .inset : .commit) { openSource() } }
                    if showsStart {
                        Pill(item.minutes.map { "Start · \(TryRow.minutes($0))" } ?? "Start", .commit) { model.startItem(item) }
                            .keyboardShortcut(.return, modifiers: .command)
                    }
                }
                if !item.step.isEmpty, !item.next.isEmpty, item.next != item.step {
                    Text(item.next).font(.system(size: 15)).lineSpacing(3).foregroundStyle(Palette.ink2).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                }
                if let cmd = item.command {
                    Text(cmd)
                        .font(.system(size: 13, design: .monospaced))
                        .foregroundStyle(Palette.ink2)
                        .textSelection(.enabled)
                        .padding(.horizontal, 14).padding(.vertical, 10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Palette.inset, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
            .padding(24)
            .background(Palette.block, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
    }

    /// The noes this Item may put out of date.
    @ViewBuilder
    private var answersNoes: some View {
        ForEach(model.noes.filter { $0.changed.contains(item.id) }) { no in
            Button { model.reveal(no.id) } label: {
                HStack(spacing: 10) {
                    CoolBar(item: no).frame(width: 44)
                    Text(no.title.isolated + (no.ruledOutOn.map { ", ruled out in \($0.title)" } ?? ", ruled out")).lineLimit(1)
                }
                .font(.system(size: 15)).foregroundStyle(Palette.ink2).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder
    private var goesWith: some View {
        let related = item.related.compactMap { model.item($0) } + model.items.filter { $0.related.contains(item.id) }
        if !related.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("Goes with").font(.system(size: 13)).foregroundStyle(Palette.ink3)
                ForEach(related.prefix(6)) { r in
                    Button { model.reveal(r.id) } label: { Text(r.title).font(.system(size: 15)).foregroundStyle(Palette.ink2).lineLimit(1).contentShape(Rectangle()) }
                        .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: Verdicts

    /// Over the composer: how it went, once something is under way; Try again on a no; the field for what happened right after.
    @ViewBuilder
    private func verdicts(_ chat: Conversation) -> some View {
        if model.askingWords == item.id {
            HStack(spacing: 12) {
                Image(systemName: item.state == .works ? "checkmark.circle" : "circle.slash").font(.system(size: 17)).accessibilityHidden(true)
                Text(item.answer).font(.system(size: 15, weight: .medium)).fixedSize()
                WordsField(item: item, size: 17, autofocus: true) { focused = true }
                if model.undo != nil { Button("Undo") { model.undoNote() }.buttonStyle(.plain).font(.system(size: 15, weight: .medium)) }
            }
            .foregroundStyle(Palette.ink)
            .padding(.horizontal, 20)
            .frame(height: 48)
            .background(Palette.float, in: Capsule())
        } else {
            let pills = pills(chat)
            if !pills.isEmpty {
                HStack(spacing: 6) {
                    ForEach(Array(pills.enumerated()), id: \.offset) { _, p in Pill(p.title, p.tone, action: p.action) }
                    Spacer(minLength: 0)
                    if item.isUnderWay || (item.isOpen && chat.hasTalked) { Pill("Open in Claude Code", .plain) { model.openInClaudeCode(item) } }
                }
            }
        }
    }

    private typealias Choice = (title: String, tone: Pill.Tone, action: () -> Void)

    private func pills(_ chat: Conversation) -> [Choice] {
        // Asked about something untried, any answer means it was tried.
        let verdict: (Verdict, Pill.Tone) -> Choice = { v, tone in (label(v), tone, { model.give(item, v, tried: item.state == .untried) }) }
        switch item.state {
        case .no where !item.isRetesting:
            return [(item.minutes.map { "Try again · \(TryRow.minutes($0))" } ?? "Try again", .commit, { model.startItem(item) }), verdict(.never, .float)]
        // Never is not offered, but the user may still change their mind here.
        case .never where !item.isRetesting: return [("Try again", .float, { model.startItem(item) })]
        case .no, .never: return [verdict(.works, .commit), verdict(.no, .float), verdict(.never, .float)]
        case .untried where canStart && (item.started != nil || chat.hasTalked):
            return [verdict(.works, .commit), verdict(.no, .float), verdict(.never, .float)]
        case .works:
            return [(label(.no), .float, { model.give(item, .no) })] + (model.intent(item.intent) == nil ? [] : [("Untried again", .float, { model.reopen(item) })])
        default: return []
        }
    }

    /// The words on a verdict: a retest says "now" and "still", something read says whether it was worth it, and a no says
    /// when it would come back.
    private func label(_ v: Verdict) -> String {
        let again = item.status == .ruledOut
        switch v {
        case .works: return item.isReading ? "Worth it" : again ? "Works now" : "Works"
        case .no: return item.isReading ? "Not worth it" : "\(again ? "Still no" : "No") · \(item.askAgain().monthAndYear)"
        case .never: return "Never"
        case .skip: return "Drop"
        }
    }

    private var canStart: Bool { model.intent(item.intent)?.canStart == true && item.isOpen && item.status != .new }

    /// Before the first Start, and for one started elsewhere whose conversation is still empty.
    private var showsStart: Bool { canStart && item.status == .untried && conversation.isEmpty }

    // MARK: Project

    private func projectMenu(_ p: Project) -> some View {
        Menu {
            if case .folder = p { Button("Open in Finder") { openProject(p) } } else { Button("Open on GitHub") { openProject(p) } }
            Button("Change…") { pickingProject = true }
            Button("Remove") { model.setProject(item, to: nil) }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: p.symbol).font(.system(size: 12))
                Text(p.name).underline()
            }
            .contentShape(Rectangle())
        }
        .popMenus()
        .fixedSize()
        .help(p.id)
        .accessibilityLabel("Project \(p.id)")
    }

    private func openProject(_ p: Project) { if let u = p.url { NSWorkspace.shared.open(u) } }

    // MARK: Edit mode

    private var canEdit: Bool { item.status != .new }

    private func editor(_ d: Draft) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            editField("Title", .title, text: bind(\.title), font: .system(size: 22, weight: .medium))
            if item.status == .ruledOut {
                editField("Why not", .reason, text: bind(\.reason), font: .serif(17))
                editField("When", .when, text: bind(\.when))
            }
            if item.kind != .thing {
                editField("Why it matters", .why, text: bind(\.why))
                editField("Next step", .next, text: bind(\.next))
            }
            editField("Short step", .step, text: bind(\.step))
            if item.command != nil || model.intent(item.intent)?.canStart == true {
                editField("Command", .command, text: bind(\.command), font: .system(size: 13, design: .monospaced))
            }
            if item.kind.isOwn { editField("Your note", .note, text: bind(\.note), font: .serif(17)) }
            VStack(alignment: .leading, spacing: 5) {
                fieldLabel("Tags")
                TagEditor(tags: bind(\.tags), adding: bind(\.adding), focus: $field)
            }
        }
        // The fields exist only after this update; focus the title on the next turn of the run loop.
        .onAppear {
            DispatchQueue.main.async {
                field = .title
                // macOS selects a field's text on focus; put the caret at the end so a keystroke adds, not replaces.
                DispatchQueue.main.async {
                    guard let editor = NSApp.keyWindow?.firstResponder as? NSTextView else { return }
                    editor.setSelectedRange(NSRange(location: (editor.string as NSString).length, length: 0))
                }
            }
        }
    }

    private func fieldLabel(_ s: String) -> some View { Text(s).font(.system(size: 13)).foregroundStyle(Palette.ink3) }

    private func editField(_ name: String, _ which: EditField, text: Binding<String>, font: Font = .system(size: 15)) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            fieldLabel(name)
            TextField(name, text: text, prompt: Text(which == .when ? "March 2023" : "").foregroundStyle(Palette.ink3), axis: .vertical)
                .textFieldStyle(.plain)
                .font(font)
                .foregroundStyle(Palette.ink)
                .lineSpacing(3)
                .focused($field, equals: which)
                .editBox(focused: field == which)
                .accessibilityLabel(name)
        }
    }

    private func bind<V>(_ key: WritableKeyPath<Draft, V>) -> Binding<V> {
        // Read while the fields go away after Save or Cancel: fall back to the Item as it was.
        Binding(get: { (draft ?? original ?? Draft(item))[keyPath: key] }, set: { draft?[keyPath: key] = $0 })
    }

    private func beginEditing() {
        guard canEdit else { return }
        draft = Draft(item)
        original = draft
    }

    private func finishEditing() {
        guard let d = draft, let original else { return }
        let change = d.change(from: original)
        if !change.isEmpty { model.edit(item, change) }
        draft = nil
    }

    private func openSource() {
        if let s = item.url, let u = URL(string: s) { NSWorkspace.shared.open(u) }
        model.touch(item)
    }

    /// Runs a confirmed command in a new Terminal window via a temporary .command file.
    private func runInTerminal(_ command: String) {
        let url = FileManager.default.temporaryDirectory.appending(path: "sift-\(item.id).command")
        // Only the exact command the user confirmed; nothing else from the Item goes into the script.
        let script = "#!/bin/zsh -l\n\(command)\n"
        try? script.write(to: url, atomically: true, encoding: .utf8)
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        NSWorkspace.shared.open(url)
        model.touch(item)
    }
}

private extension View {
    /// The reading column of an Item's page and its conversation.
    func column() -> some View { frame(maxWidth: 680, alignment: .leading).frame(maxWidth: .infinity) }
}

/// What Edit mode holds while the user types. Saved once, on Save, and only the fields that changed.
private struct Draft: Equatable {
    var title, why, next, step, command, note, reason, when: String
    var tags: [String]
    /// A tag typed but not added yet; Save keeps it.
    var adding = ""

    init(_ item: Item) {
        title = item.title
        why = item.why
        next = item.next
        step = item.step
        command = item.command ?? ""
        note = item.kind.isOwn ? item.body : ""
        reason = item.outcome ?? ""
        when = item.ruledOutOn?.title ?? ""
        // The Sorter writes tags as Claude gave them; clean them here so an untouched draft saves nothing.
        tags = ItemEdit.clean(item.tags)
    }

    /// Fields that differ from `base` (the Item when editing began), so a change made meanwhile elsewhere is kept.
    func change(from base: Draft) -> ItemEdit {
        let tags = ItemEdit.clean(self.tags + adding.split(separator: ",").map(String.init))
        func diff(_ a: String, _ b: String) -> String? {
            a.trimmingCharacters(in: .whitespacesAndNewlines) == b.trimmingCharacters(in: .whitespacesAndNewlines) ? nil : a
        }
        // A date it cannot read changes nothing; an emptied one means nobody knows.
        let given = diff(when, base.when).flatMap { w in LooseDate(typed: w)?.raw ?? (w.trimmingCharacters(in: .whitespaces).isEmpty ? "?" : nil) }
        return ItemEdit(title: diff(title, base.title), why: diff(why, base.why), next: diff(next, base.next),
                        step: diff(step, base.step), outcome: diff(reason, base.reason), when: given, command: diff(command, base.command),
                        tags: tags == base.tags ? nil : tags, note: diff(note, base.note))
    }
}

enum EditField: Hashable { case title, why, next, step, command, note, reason, when, tags }

extension View {
    /// A field on a block: tone parts it, an ink ring shows the caret is there.
    func editBox(focused: Bool) -> some View {
        padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.block, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(focused ? Palette.ink : Palette.quiet, lineWidth: focused ? 2 : 1))
    }
}

/// Tags as chips with ×, and a field that adds one on Return or comma.
private struct TagEditor: View {
    @Binding var tags: [String]
    @Binding var adding: String
    var focus: FocusState<EditField?>.Binding

    var body: some View {
        HStack(spacing: 6) {
            ForEach(tags, id: \.self) { t in
                HStack(spacing: 4) {
                    Text(t)
                    Button { tags.removeAll { $0 == t } } label: {
                        Image(systemName: "xmark").font(.system(size: 9, weight: .bold))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Palette.ink3)
                    .accessibilityLabel("Remove tag \(t)")
                }
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Palette.ink2)
                .padding(.horizontal, 10)
                .frame(height: 24)
                .background(Palette.inset, in: Capsule())
                .fixedSize()
            }
            TextField("Add tag", text: $adding, prompt: Text("Add tag"))
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .focused(focus, equals: .tags)
                .onSubmit(add)
                .onChange(of: adding) { if adding.contains(",") { add() } }
                .accessibilityLabel("Add tag")
        }
        .editBox(focused: focus.wrappedValue == .tags)
    }

    private func add() {
        let new = adding.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        tags = ItemEdit.clean(tags + new)
        adding = ""
    }
}
