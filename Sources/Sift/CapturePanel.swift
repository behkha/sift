import AppKit
import SiftCore
import SwiftUI

/// A borderless panel that can take keyboard focus without activating the app first.
final class FloatingPanel: NSPanel {
    var onKey: ((NSEvent) -> Bool)?
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    init(size: NSSize) {
        super.init(contentRect: NSRect(origin: .zero, size: size),
                   styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        isMovableByWindowBackground = false
        hidesOnDeactivate = false
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.type == .keyDown, event.modifierFlags.contains(.command), let onKey, onKey(event) { return true }
        return super.performKeyEquivalent(with: event)
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, let onKey, onKey(event) { return }
        super.sendEvent(event)
    }
}

enum CaptureKind: String, CaseIterable, Identifiable {
    case problem = "Problem", idea = "Idea", link = "Link"
    var id: String { rawValue }

    var prompt: String {
        switch self {
        case .problem: "What annoyed you?"
        case .idea: "What’s the idea?"
        case .link: "Paste a link"
        }
    }

    var symbol: String {
        switch self {
        case .problem: "exclamationmark.circle"
        case .idea: "lightbulb"
        case .link: "link"
        }
    }

    var color: Color {
        switch self {
        case .problem: Palette.problem
        case .idea: Palette.idea
        case .link: Palette.accent
        }
    }
}

enum CaptureField: Hashable { case title, why, project }

/// Where ⌘↩ ("Ask Claude") stands for the current draft.
enum WritePhase: Equatable {
    case idle, writing, written
    /// The message, and whether Settings holds the fix.
    case failed(String, settings: Bool = false)
}

@MainActor
@Observable
final class CaptureState {
    var kind: CaptureKind = .problem
    var text = ""
    var shown = false
    var focusToken = 0
    /// Which line `focusToken` focuses: the title, or Claude's why.
    var focusField: CaptureField = .title
    var phase: WritePhase = .idle
    /// Claude's why, editable, shown under the title once written.
    var why = ""
    /// The user's words and Kind before ⌘↩, for ⌘Z and for the Item's body.
    var original = ""
    var originalKind: CaptureKind = .problem
    /// Bumped to drop an answer that arrives after the user saved, stopped or closed.
    var generation = 0
    var landedAt = Date.distantPast
    /// The folder or repo this capture is about.
    var project: Project?
    /// The project list is open in place of the text.
    var picking = false
    var projectQuery = ""
    var projectIndex = 0

    var projectMatches: [Project] { ProjectChoices.shared.matches(projectQuery) }

    var canAsk: Bool { kind != .link && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    func reset() {
        generation += 1
        phase = .idle
        why = ""
        original = ""
        focusField = .title
    }
}

/// ⌥Space: the Spotlight-style glass capture panel (Capture.dc.html).
@MainActor
final class CaptureController {
    static let shared = CaptureController()
    private let state = CaptureState()
    private lazy var panel: FloatingPanel = makePanel()
    private var resignObserver: Any?

    func toggle() { panel.isVisible ? close() : show() }

    func show(kind: CaptureKind? = nil) {
        if let kind {
            if kind == .link, state.phase == .written { restore() } // never send Claude's title off as a link
            state.kind = kind
        }
        if state.kind == .link, state.text.isEmpty,
           let clip = NSPasteboard.general.string(forType: .string), Fetcher.firstURL(in: clip) == clip.trimmingCharacters(in: .whitespacesAndNewlines) {
            state.text = clip.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        position()
        panel.makeKeyAndOrderFront(nil)
        state.focusField = .title
        state.focusToken += 1
        state.shown = true
    }

    func close() {
        state.picking = false
        if state.phase == .writing { state.reset() } // the field still holds their words
        state.shown = false
        let reduce = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        DispatchQueue.main.asyncAfter(deadline: .now() + (reduce ? 0 : 0.16)) { [panel, state] in
            if !state.shown { panel.orderOut(nil) }
        }
    }

    private func save() {
        let text = state.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        // A ↩ that lands with the answer would save a title the user has not seen yet.
        if state.phase == .written, Date().timeIntervalSince(state.landedAt) < 0.3 { return }
        // Claude's title and why only once the user has seen them; otherwise the field holds their own words.
        let written = state.phase == .written
            ? Writer.Draft(title: text, why: state.why, kind: state.kind == .idea ? .idea : .problem) : nil
        let words = written == nil ? text : state.original
        let item: Item
        switch state.kind {
        case .problem: item = Capture.own(words, kind: .problem, written: written, project: state.project)
        case .idea: item = Capture.own(words, kind: .idea, written: written, project: state.project)
        case .link: item = Capture.shared(text: text, project: state.project) { updated in
            Task { @MainActor in ToastController.shared.update(updated) }
        }
        }
        if written != nil { state.kind = state.originalKind } // the next capture starts on their pick
        AppModel.shared.reload()
        state.reset()
        state.text = ""
        state.project = nil
        close()
        ToastController.shared.show(item)
    }

    /// ⌘↩: Claude rewrites the draft in place. ↩ keeps saving the user's words the whole time.
    /// While writing or failed, the field always holds their own words (`original`).
    private func ask() {
        guard state.canAsk, state.phase != .writing else { return }
        if state.phase == .written {
            // Asking again starts from their words, never from Claude's last title.
            state.text = state.original
            state.kind = state.originalKind
        } else {
            state.original = state.text
            state.originalKind = state.kind
        }
        state.generation += 1
        let gen = state.generation
        let note = state.original
        let kind: Kind = state.originalKind == .idea ? .idea : .problem
        state.phase = .writing
        // Blocking work off the cooperative pool; the panel keeps its own deadline in case claude hangs.
        DispatchQueue.global(qos: .userInitiated).async {
            let result = Writer.write(note, kind: kind)
            DispatchQueue.main.async { MainActor.assumeIsolated { CaptureController.shared.receive(result, generation: gen) } }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + Writer.timeout + 1) { [weak self] in
            self?.receive(.failure(.failed("timeout")), generation: gen)
        }
    }

    private func receive(_ result: Result<Writer.Draft, Claude.Failure>, generation: Int) {
        guard generation == state.generation, state.phase == .writing else { return }
        let reduce = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        switch result {
        case .success(let d):
            withAnimation(Motion.snappy(reduce)) {
                state.text = d.title
                state.why = d.why
                state.kind = d.kind == .idea ? .idea : .problem
                state.phase = .written
            }
            state.landedAt = Date()
            AccessibilityNotification.Announcement("Claude wrote: \(d.title)").post()
        case .failure(let f):
            let message = Self.message(f)
            withAnimation(Motion.snappy(reduce)) { state.phase = .failed(message, settings: f.needsSettings) }
            AccessibilityNotification.Announcement(message).post()
        }
        refocus()
    }

    /// The title field comes back into the view in this update; focus it on the next turn so it takes.
    /// The caret goes to the end (a focused field selects all, and one keystroke would wipe the line),
    /// and the editor's undo history is dropped so ⌘Z can't bring back text from before.
    private func refocus(_ field: CaptureField = .title, clearUndo: Bool = false) {
        DispatchQueue.main.async { [state, panel] in
            state.focusField = field
            state.focusToken += 1
            DispatchQueue.main.async {
                guard let editor = panel.firstResponder as? NSTextView else { return }
                editor.setSelectedRange(NSRange(location: (editor.string as NSString).length, length: 0))
                if clearUndo { editor.undoManager?.removeAllActions() }
            }
        }
    }

    static func message(_ f: Claude.Failure) -> String {
        switch f {
        case .notInstalled: return "Claude Code isn’t installed."
        case .notLoggedIn: return "Claude is signed out."
        case .usageLimit: return "Claude’s usage limit is reached for now."
        case .failed(let s) where s == "timeout": return "Claude took too long. Your words are still here."
        case .failed(let s):
            // First sentence of what claude said, without its "API Error:" prefix.
            let t = s.replacingOccurrences(of: "API Error:", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
            let first = t.split(separator: ".", maxSplits: 1).first.map(String.init) ?? t
            return first.isEmpty ? "Claude couldn’t answer." : "Claude couldn’t answer: \(first.prefix(90))."
        }
    }

    /// ⌘Z after ⌘↩: the user's words and Kind come back.
    private func restore() {
        let reduce = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        withAnimation(Motion.snappy(reduce)) {
            state.text = state.original
            state.kind = state.originalKind
            state.reset()
        }
        // Edits to Claude's title must not be undone onto their words.
        refocus(clearUndo: true)
    }

    /// Kind changes from Tab or a click. Link from Claude's version first puts their words back.
    func switchKind(to next: CaptureKind) {
        guard state.phase != .writing else { return }
        if next == .link, state.phase == .written { restore() }
        if next == .link, case .failed = state.phase { state.reset() }
        withAnimation(Motion.snappy(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)) { state.kind = next }
    }

    /// ⌘P: pick the folder or repo this capture is about.
    func openProjects() {
        guard state.phase != .writing else { return }
        ProjectChoices.shared.load()
        state.projectQuery = ""
        state.projectIndex = 0
        state.picking = true
        refocus(.project)
    }

    func closeProjects() {
        state.picking = false
        refocus()
    }

    func pick(_ p: Project?) {
        state.project = p
        closeProjects()
    }

    /// `picking` stays on while the folder panel is up, so losing focus to it does not close the capture panel.
    func chooseFolder() {
        let p = ProjectChoices.chooseFolder()
        panel.makeKeyAndOrderFront(nil)
        if let p { pick(p) } else { refocus(.project) }
    }

    private func cycleKind() {
        let all = CaptureKind.allCases
        switchKind(to: all[(all.firstIndex(of: state.kind)! + 1) % all.count])
    }

    private func position() {
        let screen = NSScreen.main ?? NSScreen.screens[0]
        let f = screen.visibleFrame
        let size = panel.frame.size
        panel.setFrameOrigin(NSPoint(x: f.midX - size.width / 2, y: f.minY + f.height * 0.72 + 115 - size.height))
    }

    private func makePanel() -> FloatingPanel {
        let p = FloatingPanel(size: NSSize(width: 680, height: 420))
        let view = CaptureView(state: state, onSave: { [weak self] in self?.save() },
                               onKind: { [weak self] k in self?.switchKind(to: k) })
        // Room for the project list; the empty part is clear and lets clicks through.
        let host = NSHostingView(rootView: view)
        host.sizingOptions = []
        p.contentView = host
        p.onKey = { [weak self] e in
            guard let self else { return false }
            let flags = e.modifierFlags.intersection(.deviceIndependentFlagsMask)
            let cmd = flags.contains(.command)
            if state.picking {
                switch Int(e.keyCode) {
                case 53: closeProjects(); return true
                case 125: state.projectIndex = min(state.projectIndex + 1, state.projectMatches.count); return true
                case 126: state.projectIndex = max(state.projectIndex - 1, 0); return true
                case 48: return true
                case 36, 76:
                    let m = state.projectMatches
                    if state.projectIndex < m.count { pick(m[state.projectIndex]) } else { chooseFolder() }
                    return true
                default: return false
                }
            }
            if cmd, e.charactersIgnoringModifiers?.lowercased() == "p" { openProjects(); return true }
            switch Int(e.keyCode) {
            case 53: // esc stops Claude first, then closes
                if state.phase == .writing { state.reset(); refocus() } else { close() }
                return true
            case 48: // tab: switches Kind; on Claude's version it moves between title and why
                if state.phase == .writing { return true }
                if state.phase == .written {
                    refocus(state.focusField == .title ? .why : .title); return true
                }
                cycleKind(); return true
            case 36, 76: // return
                if cmd { if !e.isARepeat { ask() }; return true }
                if state.phase == .writing { if !e.isARepeat { save() }; return true } // the field is not editable while writing
                return false
            default:
                // ⌘Z by character, so it follows the keyboard layout. ⇧⌘Z stays redo.
                if cmd, !flags.contains(.shift), state.phase == .written,
                   e.charactersIgnoringModifiers?.lowercased() == "z" {
                    restore(); return true
                }
                return state.phase == .writing && !cmd // the draft is frozen while Claude writes
            }
        }
        resignObserver = NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: p, queue: .main) { [weak self] _ in
            // While picking a project the panel stays, so a folder can be dragged in from Finder.
            Task { @MainActor in if let self, !self.state.picking { self.close() } }
        }
        return p
    }
}

struct CaptureView: View {
    @Bindable var state: CaptureState
    var onSave: () -> Void
    var onKind: (CaptureKind) -> Void
    @FocusState private var focused: CaptureField?
    @Namespace private var seg
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                segmented
                Spacer()
                projectButton
            }
            if state.picking { projects } else { draft }
        }
        .padding(14)
        .frame(width: 600, alignment: .leading)
        .siftGlass(in: RoundedRectangle(cornerRadius: 26, style: .continuous), reduceTransparency: reduceTransparency, frosted: true)
        .dropDestination(for: URL.self) { urls, _ in
            guard let u = urls.first, let p = Project(u.isFileURL ? u.path(percentEncoded: false) : u.absoluteString) else { return false }
            if case .folder(let path) = p {
                var dir: ObjCBool = false
                guard FileManager.default.fileExists(atPath: path, isDirectory: &dir), dir.boolValue else { return false }
            }
            CaptureController.shared.pick(p)
            return true
        }
        .scaleEffect(state.shown || reduceMotion ? 1 : 0.96)
        .opacity(state.shown ? 1 : 0)
        .animation(reduceMotion ? .easeOut(duration: 0.12) : .smooth(duration: 0.28), value: state.shown)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .padding(.top, 10)
        .onChange(of: state.focusToken) { focused = state.focusField }
        .onChange(of: state.text) { if case .failed = state.phase { state.phase = .idle } }
        .onAppear { focused = .title }
    }

    @ViewBuilder
    private var draft: some View {
            HStack(spacing: 12) {
                Image(systemName: writing ? "sparkles" : state.kind.symbol)
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(writing ? Palette.brief : state.kind.color)
                    .frame(width: 22, height: 22)
                    .contentTransition(.symbolEffect(.replace))
                if writing {
                    WritingText(text: state.text, reduceMotion: reduceMotion)
                } else {
                    TextField(state.kind.prompt, text: $state.text)
                        .textFieldStyle(.plain)
                        .font(.system(size: 18))
                        .tracking(-0.2)
                        .foregroundStyle(Palette.label)
                        .focused($focused, equals: .title)
                        .onSubmit(onSave)
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            if state.phase == .written {
                TextField("Why", text: $state.why)
                    .textFieldStyle(.plain)
                    .font(.system(size: 14))
                    .foregroundStyle(Palette.body)
                    .focused($focused, equals: .why)
                    .onSubmit(onSave)
                    .padding(.leading, 40)
                    .padding(.top, -10)
                    .transition(.opacity)
            }
            if case .failed(let message, let settings) = state.phase {
                HStack(spacing: 10) {
                    Text(message)
                    if settings {
                        Button("Open Settings") { CaptureController.shared.close(); WindowOpener.settings() }.buttonStyle(.glass)
                    }
                }
                    .font(.system(size: 13))
                    .foregroundStyle(Palette.warning)
                    .lineLimit(2)
                    .padding(.leading, 40)
                    .padding(.top, -10)
                    .transition(.opacity)
                    .accessibilityAddTraits(.updatesFrequently)
            }
            HStack(spacing: 16) {
                switch state.phase {
                case .writing:
                    if reduceMotion { Text("Writing…").fontWeight(.semibold).foregroundStyle(Palette.label) }
                    Text("↩ Save as typed")
                    Text("esc Stop")
                case .written:
                    Text("↩ Save")
                    Text("⌘Z Your words")
                    Text("esc Close")
                case .failed:
                    Text("↩ Save as typed")
                    Text("⌘↩ Try again")
                    Text("esc Close")
                case .idle:
                    Text("↩ Save")
                    if state.kind != .link { Text("⌘↩ Ask Claude") }
                    Text("⌘P Project")
                    Text("⇥ Switch kind")
                    Text("esc Close")
                }
                Spacer()
                Text("⌥Space")
            }
            .font(.system(size: 11))
            .foregroundStyle(Palette.secondary)
            .padding(.horizontal, 6)
    }

    private var projectButton: some View {
        Button { state.picking ? CaptureController.shared.closeProjects() : CaptureController.shared.openProjects() } label: {
            HStack(spacing: 5) {
                Image(systemName: state.project?.symbol ?? "folder").font(.system(size: 11))
                    .foregroundStyle(state.project == nil ? Palette.secondary : Palette.accent)
                Text(state.project?.name ?? "Project").lineLimit(1)
            }
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(Palette.body)
            .padding(.horizontal, 10)
            .frame(maxWidth: 260)
            .fixedSize()
            .frame(height: 26)
            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .disabled(writing)
        .contextMenu { if state.project != nil { Button("Remove") { CaptureController.shared.pick(nil) } } }
        .accessibilityLabel(state.project.map { "Project \($0.id)" } ?? "Project")
    }

    @ViewBuilder
    private var projects: some View {
        TextField("Folder, repo or link", text: $state.projectQuery)
            .textFieldStyle(.plain)
            .font(.system(size: 18))
            .foregroundStyle(Palette.label)
            .focused($focused, equals: .project)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .onChange(of: state.projectQuery) { state.projectIndex = 0 }
        ProjectRows(matches: state.projectMatches, index: state.projectIndex,
                    onPick: { CaptureController.shared.pick($0) }, onChoose: { CaptureController.shared.chooseFolder() })
        HStack(spacing: 16) {
            Text("↩ Pick")
            if state.project != nil {
                Button("Remove project") { CaptureController.shared.pick(nil) }.buttonStyle(.plain).focusable(false)
            }
            Text("esc Back")
        }
        .font(.system(size: 11))
        .foregroundStyle(Palette.secondary)
        .padding(.horizontal, 6)
    }

    private var writing: Bool { state.phase == .writing }

    private var segmented: some View {
        HStack(spacing: 2) {
            ForEach(CaptureKind.allCases) { k in
                let on = state.kind == k
                Button {
                    onKind(k)
                } label: {
                    Text(k.rawValue)
                        .font(.system(size: 12, weight: on ? .semibold : .medium))
                        .foregroundStyle(on ? Palette.label : Palette.body)
                        .padding(.horizontal, 14)
                        .frame(height: 26)
                        .background {
                            if on {
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(Palette.card)
                                    .shadow(color: .black.opacity(0.12), radius: 1.5, y: 1)
                                    .matchedGeometryEffect(id: "seg", in: seg)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focusable(false)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(2)
        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

/// The user's words while Claude writes: dimmed, with a slow light passing over them (static under Reduce Motion).
struct WritingText: View {
    var text: String
    var reduceMotion: Bool

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.6) / 1.6
            let x = -0.2 + t * 1.4
            Text(text)
                .font(.system(size: 18))
                .tracking(-0.2)
                .lineLimit(1)
                .truncationMode(.tail)
                .foregroundStyle(reduceMotion ? AnyShapeStyle(Palette.secondary) : AnyShapeStyle(LinearGradient(stops: [
                    .init(color: Palette.secondary, location: 0),
                    .init(color: Palette.secondary, location: min(max(x - 0.15, 0), 1)),
                    .init(color: Palette.brief, location: min(max(x, 0), 1)),
                    .init(color: Palette.secondary, location: min(max(x + 0.15, 0), 1)),
                    .init(color: Palette.secondary, location: 1),
                ], startPoint: .leading, endPoint: .trailing)))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityLabel("Claude is writing: \(text)")
    }
}
