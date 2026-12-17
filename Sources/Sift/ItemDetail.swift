import AppKit
import SiftCore
import SwiftUI

/// The solid reading pane for one Item, with a floating glass toolbar.
struct ItemDetail: View {
    @Environment(AppModel.self) private var model
    let item: Item
    @LocalState private var confirmInstall = false
    @LocalState private var pickingProject = false
    /// The Project popover asked for by Open in Claude Code: shown at the chips, where the click was.
    @LocalState private var pickingForCode = false
    /// Edit mode (approved in docs/design/edit-options.html): the pane turns into fields, Done saves once.
    @LocalState private var draft: Draft?
    /// The Item's words when editing began: only what the user changed since is saved.
    @LocalState private var original: Draft?
    @FocusState private var field: EditField?

    private var conversation: Conversation { ChatHub.shared.conversation(for: .item(item.id)) }

    var body: some View {
        let chat = conversation
        ChatScroll(conversation: chat, startAtBottom: false) {
            VStack(alignment: .leading, spacing: 22) {
                if let draft { editor(draft) } else {
                    reading
                    if !chat.entries.isEmpty || chat.streaming || chat.failure != nil {
                        Hairline()
                        ConversationView(conversation: chat)
                    }
                }
            }
            .frame(maxWidth: 600, alignment: .leading)
            .padding(.leading, 48)
            .padding(.trailing, 56)
            .padding(.top, 60)
            .padding(.bottom, 180)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .overlay(alignment: .topTrailing) { toolbar.padding(.trailing, 16).padding(.top, 12) }
        .overlay(alignment: .bottom) {
            if draft == nil {
                ComposerDock {
                    Composer(hint: "Ask about this", conversation: chat, chips: chips(chat)) { chat.send($0) }
                }
                .popover(isPresented: $pickingForCode, arrowEdge: .top) { ProjectPopover(item: item).environment(model) }
            }
        }
        .contextMenu { if !chat.isEmpty { Button("Clear Conversation") { chat.clear() } } }
        // Open in Claude Code needs a folder: ask with the Project popover, then go on once one is set.
        .onChange(of: model.claudeCodeWaiting) { if model.claudeCodeWaiting == item.id { pickingForCode = true } }
        .onChange(of: pickingForCode) {
            guard !pickingForCode, model.claudeCodeWaiting == item.id else { return }
            if case .folder? = model.library.load(item.id)?.project { model.openInClaudeCode(item) } else { model.claudeCodeWaiting = nil }
        }
        .background {
            Button("") { beginEditing() }.keyboardShortcut("e", modifiers: .command).hidden().disabled(!canEdit || draft != nil)
        }
        // Leaving the Item (another one picked, window closed) keeps what was typed, as Done would.
        .onDisappear { finishEditing() }
        .onAppear { if item.status == .sorted, Date().timeIntervalSince(item.touched ?? .distantPast) > 3600 { model.touch(item) } }
        .alert("Run this command?", isPresented: $confirmInstall) {
            Button("Run in Terminal") { runInTerminal(item.command ?? "") }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(item.command ?? "")
        }
    }

    @ViewBuilder
    private var reading: some View {
                VStack(alignment: .leading, spacing: 6) {
                    Text(label)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Palette.text(model.intent(item.intent)))
                    Text(item.title)
                        .font(.system(size: 26, weight: .bold))
                        .tracking(-0.5)
                        .fixedSize(horizontal: false, vertical: true)
                        .direction(of: item.title)
                        .foregroundStyle(Palette.label)
                        .textSelection(.enabled)
                    Text(meta)
                        .font(.system(size: 13))
                        .foregroundStyle(Palette.secondary)
                    if let p = item.project { projectChip(p) }
                }
                if !item.summary.isEmpty {
                    Text(item.summary)
                        .font(.serif(17))
                        .lineSpacing(6)
                        .foregroundStyle(Palette.label)
                        .textSelection(.enabled)
                        .direction(of: item.summary)
                } else if item.status == .new {
                    Text("Sorting in a minute.")
                        .font(.serif(17))
                        .foregroundStyle(Palette.secondary)
                }
                if item.kind.isOwn, !item.summary.isEmpty, !item.body.isEmpty { ownWords }
                if item.status == .triage {
                    VStack(alignment: .leading, spacing: 10) {
                        if let u = item.unsure { Text(u).font(.system(size: 13)).foregroundStyle(Palette.secondary) }
                        IntentRow(item: item) { model.accept(item, as: $0) }
                    }
                }
                switch item.status {
                case .done, .dropped: finishedState
                default: nextStep
                }
                if let guardNote = item.scopeGuard {
                    well(title: "Scope Guard") {
                        Text(guardNote).font(.system(size: 14)).foregroundStyle(Palette.label).lineSpacing(3)
                    }
                }
                goesWith
                if item.summary.isEmpty, !item.body.isEmpty {
                    Text(item.body.prefix(1200))
                        .font(.serif(15))
                        .lineSpacing(5)
                        .foregroundStyle(Palette.body)
                        .textSelection(.enabled)
                }
    }

    // MARK: Parts

    /// Once started or talking (CONTRACT §4): Open in Claude Code (the filled one), Done, Drop it. Done is the same
    /// everywhere: done at once, on this Mac, then "What came of it?" in place.
    private func chips(_ chat: Conversation) -> [Composer.Chip] {
        guard item.status == .sorted || item.status == .triage, chat.hasTalked || item.started != nil else { return [] }
        var c = [Composer.Chip(title: "Open in Claude Code", primary: true) { model.openInClaudeCode(item) }]
        if canStart { c.append(.init(title: "Done") { model.finishAsking(item) }) }
        c.append(.init(title: "Drop it") { model.dropWithUndo(item) })
        return c
    }

    private var canStart: Bool { model.intent(item.intent)?.canStart == true && item.status == .sorted }

    /// Done: a green check, the day, what came of it (editable) and a quiet Reopen. Dropped: the word and Reopen.
    private var finishedState: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: item.status == .done ? "checkmark.circle.fill" : "xmark.circle")
                    .font(.system(size: 18))
                    .foregroundStyle(item.status == .done ? Palette.green : Palette.secondary)
                Text(item.status == .done ? "Done" : "Dropped").font(.system(size: 15, weight: .semibold)).foregroundStyle(Palette.label)
                if let d = item.doneAt {
                    Text(DonePage.when(d)).font(.system(size: 13)).foregroundStyle(Palette.secondary)
                }
                Spacer()
                QuietButton("Reopen") { model.reopen(item) }
            }
            if item.status == .done {
                OutcomeField(item: item, autofocus: model.askingOutcome == item.id) { model.askingOutcome = nil }
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.well, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .contain)
    }

    /// The Intent's name in its colour (ChatPage.dc.html); "Triage" while it waits there.
    private var label: String {
        if item.needsTriage(model.intentIDs) { return "Triage" }
        return item.intent.map { model.intents.title($0) } ?? item.kind.title
    }

    private var meta: String {
        var parts: [String] = []
        if let d = item.displayURL { parts.append(d) } else if let a = item.author { parts.append(a) }
        let when = item.created.formatted(.relative(presentation: .named))
        parts.append(item.source == .you ? "noted \(when)" : "shared \(when)\(item.source == .x ? " from X" : "")")
        return parts.joined(separator: " · ")
    }

    @ViewBuilder
    private var nextStep: some View {
        if !item.next.isEmpty || item.command != nil {
            well(title: "Next step") {
                if !item.next.isEmpty {
                    Text(item.next).font(.system(size: 14)).foregroundStyle(Palette.label).lineSpacing(3)
                }
                if let cmd = item.command {
                    Text(cmd)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(Palette.body)
                        .textSelection(.enabled)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 9)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Palette.content, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Palette.hairline.opacity(0.8), lineWidth: 0.5))
                }
                actions
            }
        } else {
            actions
        }
    }

    /// Start is the one filled button (CONTRACT §4); without one, opening the source is. Before Start the one Done sits
    /// here; once started or talking it is the chip under the conversation, and Start shows again only for a started
    /// Item whose conversation is empty (it then sends the Start text).
    @ViewBuilder
    private var actions: some View {
        let chat = conversation
        let fresh = item.started == nil && !chat.hasTalked
        let showStart = canStart && (fresh || (item.started != nil && chat.isEmpty))
        HStack(spacing: 8) {
            if showStart {
                FilledButton(title: "Start", big: true) { model.startItem(item) }
                    .keyboardShortcut(.return, modifiers: .command)
            }
            if item.command != nil {
                QuietButton("Install…", big: true) { confirmInstall = true }
            } else if item.url != nil {
                if canStart { QuietButton("Open", big: true) { openSource() } }
                else { FilledButton(title: "Open", big: true) { openSource() } }
            }
            if canStart, fresh {
                QuietButton("Done", big: true) { model.finishAsking(item) }
            }
        }
    }

    @ViewBuilder
    private var goesWith: some View {
        let related = item.related.compactMap { model.item($0) }
            + model.items.filter { $0.related.contains(item.id) }
        if !related.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("Goes with")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Palette.secondary)
                ForEach(related.prefix(6)) { r in
                    Text(r.kind == .problem ? "\(r.kind.title) · “\(r.title)”" : "\(r.kind.title) · \(r.title)")
                        .font(.system(size: 13))
                        .foregroundStyle(Palette.label)
                }
            }
        }
    }

    private func projectChip(_ p: Project) -> some View {
        Menu {
            if case .folder = p { Button("Open in Finder") { openProject(p) } } else { Button("Open on GitHub") { openProject(p) } }
            Button("Change…") { pickingProject = true }
            Button("Remove") { model.setProject(item, to: nil) }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: p.symbol).font(.system(size: 11)).foregroundStyle(Palette.secondary)
                Text(p.name)
            }
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(Palette.body)
            .padding(.horizontal, 9)
            .frame(height: 24)
            .background(Palette.well, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .contentShape(Rectangle())
        }
        .popMenus()
        .fixedSize()
        .padding(.top, 4)
        .help(p.id)
        .accessibilityLabel("Project \(p.id)")
    }

    private func openProject(_ p: Project) { if let u = p.url { NSWorkspace.shared.open(u) } }

    private func well<C: View>(title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Palette.secondary)
            content()
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.well, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    @ViewBuilder
    private var toolbar: some View {
        if draft != nil { editBar } else { readBar }
    }

    private var editBar: some View {
        GlassEffectContainer {
            HStack(spacing: 2) {
                Button("Cancel") { cancelEditing() }
                    .keyboardShortcut(.cancelAction)
                    .buttonStyle(.plain)
                    .padding(.horizontal, 12)
                    .frame(height: 30)
                    .contentShape(Capsule())
                Button("Done") { finishEditing() }
                    .keyboardShortcut(.return, modifiers: .command)
                    .buttonStyle(.plain)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .frame(height: 30)
                    .background(Palette.accent, in: Capsule())
                    .contentShape(Capsule())
            }
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(Palette.label)
            .padding(2)
            .glassEffect(.regular.interactive(), in: Capsule())
        }
    }

    private var readBar: some View {
        GlassEffectContainer {
            HStack(spacing: 2) {
                Menu {
                    ForEach(model.intents) { i in
                        // Its list changes with it.
                        Button(i.name) { model.accept(item, as: i.id); model.reveal(item.id) }.disabled(i.id == item.intent && item.status == .sorted)
                    }
                    Divider()
                    Button("Drop") { model.drop(item) }
                } label: {
                    Image(systemName: "arrow.left.arrow.right").frame(width: 34, height: 30)
                }
                .menuStyle(.button)
                .menuIndicator(.hidden)
                .buttonStyle(.plain)
                .fixedSize()
                .help("Change intent")
                .accessibilityLabel("Change intent")
                if item.scopeGuard != nil || item.intent == "build" {
                    ProjectBriefTool(item: item)
                }
                toolButton("folder", "Project") { pickingProject = true }
                    .popover(isPresented: $pickingProject, arrowEdge: .bottom) { ProjectPopover(item: item).environment(model) }
                if canEdit {
                    toolButton("pencil", "Edit") { beginEditing() }
                }
                toolButton("trash", "Delete") { model.delete(item) }
            }
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(Palette.body)
            .padding(2)
            .glassEffect(.regular.interactive(), in: Capsule())
        }
    }

    // MARK: Edit mode

    private var canEdit: Bool { item.status != .new }

    private var ownWords: some View {
        Text(item.body)
            .font(.serif(15))
            .lineSpacing(5)
            .foregroundStyle(Palette.body)
            .textSelection(.enabled)
            .padding(.leading, 12)
            .overlay(alignment: .leading) { Rectangle().fill(Palette.hairline).frame(width: 2) }
    }

    private func editor(_ d: Draft) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(label)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Palette.text(model.intent(item.intent)))
            editField("Title", .title, text: bind(\.title), font: .system(size: 22, weight: .bold))
            editField("Why it matters", .why, text: bind(\.why))
            editField("Next step", .next, text: bind(\.next))
            editField("Short step", .step, text: bind(\.step))
            if item.command != nil || model.intent(item.intent)?.canStart == true {
                editField("Command", .command, text: bind(\.command), font: .system(size: 12, design: .monospaced))
            }
            if item.kind.isOwn {
                editField("Your note", .note, text: bind(\.note), font: .serif(15))
            }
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

    private func fieldLabel(_ s: String) -> some View {
        Text(s).font(.system(size: 12, weight: .semibold)).foregroundStyle(Palette.secondary)
    }

    private func editField(_ name: String, _ which: EditField, text: Binding<String>, font: Font = .system(size: 14)) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            fieldLabel(name)
            TextField(name, text: text, prompt: Text(""), axis: .vertical)
                .textFieldStyle(.plain)
                .font(font)
                .foregroundStyle(Palette.label)
                .lineSpacing(3)
                .focused($field, equals: which)
                .editBox(focused: field == which)
                .accessibilityLabel(name)
        }
    }

    private func bind<V>(_ key: WritableKeyPath<Draft, V>) -> Binding<V> {
        // Read while the fields go away after Done or Cancel: fall back to the Item as it was.
        Binding(get: { (draft ?? original ?? Draft(item))[keyPath: key] }, set: { draft?[keyPath: key] = $0 })
    }

    private func beginEditing() {
        guard canEdit else { return }
        draft = Draft(item)
        original = draft
    }

    private func cancelEditing() { draft = nil }

    private func finishEditing() {
        guard let d = draft, let original else { return }
        let change = d.change(from: original)
        if !change.isEmpty { model.edit(item, change) }
        draft = nil
    }

    private func toolButton(_ symbol: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).frame(width: 34, height: 30).contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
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

/// What Edit mode holds while the user types. Saved once, on Done, and only the fields that changed.
private struct Draft: Equatable {
    var title, why, next, step, command, note: String
    var tags: [String]
    /// A tag typed but not added yet; Done keeps it.
    var adding = ""

    init(_ item: Item) {
        title = item.title
        why = item.why
        next = item.next
        step = item.step
        command = item.command ?? ""
        note = item.kind.isOwn ? item.body : ""
        // The Sorter writes tags as Claude gave them; clean them here so an untouched draft saves nothing.
        tags = ItemEdit.clean(item.tags)
    }

    /// Fields that differ from `base` (the Item when editing began), so a change made meanwhile elsewhere is kept.
    func change(from base: Draft) -> ItemEdit {
        let tags = ItemEdit.clean(self.tags + adding.split(separator: ",").map(String.init))
        func diff(_ a: String, _ b: String) -> String? {
            a.trimmingCharacters(in: .whitespacesAndNewlines) == b.trimmingCharacters(in: .whitespacesAndNewlines) ? nil : a
        }
        return ItemEdit(title: diff(title, base.title), why: diff(why, base.why), next: diff(next, base.next),
                        step: diff(step, base.step), command: diff(command, base.command), tags: tags == base.tags ? nil : tags,
                        note: diff(note, base.note))
    }
}

enum EditField: Hashable { case title, why, next, step, command, note, tags }

extension View {
    /// A solid field box with the system focus ring colour while it has focus.
    func editBox(focused: Bool) -> some View {
        padding(.horizontal, 10)
            .padding(.vertical, 7)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.content, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(focused ? Palette.accent : Palette.hairline.opacity(1.4), lineWidth: focused ? 1 : 0.5))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Palette.accent.opacity(focused ? 0.35 : 0), lineWidth: 3).padding(-3))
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
                    .foregroundStyle(Palette.secondary)
                    .accessibilityLabel("Remove tag \(t)")
                }
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Palette.body)
                .padding(.horizontal, 8)
                .frame(height: 22)
                .background(Palette.well, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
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
