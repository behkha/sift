import AppKit
import SiftCore
import SwiftUI

/// The conversation as it reads (ChatPage.dc.html): the user's words in a bubble, Claude's in serif, tool lines grey with
/// Undo for a change. Right-to-left blocks are laid out right to left. Selectable.
struct ConversationView: View {
    @Environment(AppModel.self) private var model
    let conversation: Conversation

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(conversation.entries) { e in
                switch e.kind {
                case .you:
                    Text(e.text)
                        .font(.system(size: 14))
                        .lineSpacing(3)
                        .foregroundStyle(Palette.label)
                        .textSelection(.enabled)
                        .multilineTextAlignment(e.text.startsRightToLeft ? .trailing : .leading)
                        .environment(\.layoutDirection, e.text.startsRightToLeft ? .rightToLeft : .leftToRight)
                        .padding(.horizontal, 15)
                        .padding(.vertical, 9)
                        .background(Palette.well, in: UnevenRoundedRectangle(topLeadingRadius: 18, bottomLeadingRadius: 18,
                                                                              bottomTrailingRadius: 5, topTrailingRadius: 18, style: .continuous))
                        .frame(maxWidth: 440, alignment: .trailing)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .accessibilityLabel("You: \(e.text)")
                case .claude:
                    AnswerView(text: e.text)
                case .tool:
                    ToolLineView(entry: e) { conversation.undo(e) }
                }
            }
            if conversation.streaming, conversation.entries.last?.kind != .claude {
                ProgressView().controlSize(.small).accessibilityLabel("Claude is answering")
            }
            if let f = conversation.failure { FailureLine(failure: f) { conversation.retry() } }
        }
    }
}

/// Claude's words in serif, block by block (paragraph, heading, list, quote, code).
struct AnswerView: View {
    let text: String
    @Environment(AppModel.self) private var model

    /// Item ids an answer links to (`sift://open?item=<id>`), in order, once each.
    static func items(in text: String) -> [String] {
        var out: [String] = []
        for m in text.matches(of: #/sift://open\?item=([A-Za-z0-9._%-]+)/#) {
            let id = String(m.1).removingPercentEncoding ?? String(m.1)
            if !out.contains(id) { out.append(id) }
        }
        return out
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(MarkdownBlock.parse(text).enumerated()), id: \.offset) { _, b in
                block(b).direction(of: b.text)
            }
            let linked = Self.items(in: text).compactMap { model.item($0) }
            if !linked.isEmpty {
                // The Items the answer names, as buttons too: a link inside selectable text is easy to miss.
                FlowRow(items: linked) { i in
                    model.libraryChat = nil
                    model.reveal(i.id)
                }
            }
        }
        .textSelection(.enabled)
        .environment(\.openURL, OpenURLAction { url in
            // Items open in place; anything else in the browser.
            // Any other sift:// link (add, capture) could be planted by a page Claude read: never pass it on.
            if url.scheme == "sift" {
                if let id = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "item" })?.value {
                    model.libraryChat = nil
                    model.reveal(id)
                }
                return .handled
            }
            return .systemAction
        })
    }

    @ViewBuilder
    private func block(_ b: MarkdownBlock) -> some View {
        switch b {
        case .paragraph(let s):
            Text(markdown: s).font(.serif(16)).lineSpacing(5).foregroundStyle(Palette.label).fixedSize(horizontal: false, vertical: true)
        case .heading(let level, let s):
            Text(markdown: s).font(.serif(level <= 2 ? 19 : 17, weight: .semibold)).foregroundStyle(Palette.label)
        case .list(let items, let ordered):
            VStack(alignment: .leading, spacing: 5) {
                ForEach(Array(items.enumerated()), id: \.offset) { n, s in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(ordered ? "\(n + 1)." : "•").foregroundStyle(Palette.secondary)
                        Text(markdown: s).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .font(.serif(16)).lineSpacing(4).foregroundStyle(Palette.label)
        case .quote(let s):
            Text(markdown: s).font(.serif(15)).italic().foregroundStyle(Palette.body)
                .padding(.leading, 12)
                .overlay(alignment: .leading) { Rectangle().fill(Palette.hairline).frame(width: 2) }
        case .code(let s):
            Text(s)
                .font(.system(size: 12, design: .monospaced))
                .lineSpacing(4)
                .foregroundStyle(Palette.body)
                .padding(.horizontal, 13)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Palette.well, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .environment(\.layoutDirection, .leftToRight)
        }
    }
}

/// Item buttons under an answer: tile and title.
struct FlowRow: View {
    @Environment(AppModel.self) private var model
    let items: [Item]
    var open: (Item) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(items.prefix(5)) { i in
                Button { open(i) } label: {
                    HStack(spacing: 8) {
                        IntentTile(intent: model.intent(i.intent), size: 18)
                        Text(i.title).font(.system(size: 13, weight: .medium)).foregroundStyle(Palette.label).lineLimit(1)
                    }
                    .padding(.horizontal, 10)
                    .frame(height: 30)
                    .background(Palette.well, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Open \(i.title)")
            }
        }
    }
}

struct ToolLineView: View {
    let entry: ChatEntry
    var undo: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: entry.undo == nil ? "magnifyingglass" : "pencil").font(.system(size: 11))
            Text(entry.undone ? "Undone: \(entry.text)" : entry.text).lineLimit(2)
            if entry.undo != nil, !entry.undone {
                Button("Undo", action: undo)
                    .buttonStyle(.plain)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Palette.accent)
            }
        }
        .font(.system(size: 12))
        .foregroundStyle(Palette.secondary)
        .accessibilityElement(children: .combine)
    }
}

/// What went wrong, and what to do: sign in, wait for the limit, check the connection, or try again.
struct FailureLine: View {
    @Environment(AppModel.self) private var model
    let failure: Claude.Failure
    var retry: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Label(text, systemImage: "exclamationmark.triangle").font(.system(size: 12)).foregroundStyle(Palette.warning)
            if failure.needsSettings { QuietButton("Open Settings") { model.libraryChat = nil; model.section = .settings } }
            QuietButton("Try again", action: retry)
        }
    }

    private var text: String {
        switch failure {
        case .notLoggedIn: "Claude is signed out. Sign in from Settings, then try again."
        case .notInstalled: "Claude Code isn’t installed. Settings shows how."
        case .usageLimit: "Claude’s usage limit is reached. Try again when it resets."
        case .failed(let s):
            ["network", "offline", "connect", "enotfound", "timed out", "econn"].contains { s.lowercased().contains($0) }
                ? "Can’t reach Claude. Check the connection and try again." : failure.note
        }
    }
}

// MARK: The composer

/// The floating field at the bottom of a page: chips over it, Items that match the typed words above it (↓ then ↩ opens
/// one; ↩ asks), ⌘K focuses it. Glass, because it floats (CLAUDE.md).
struct Composer: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    let hint: String
    let conversation: Conversation?
    var findsItems = false
    var chips: [Chip] = []
    /// Sends; false when it could not go yet (an answer is still coming), so the text stays.
    var onAsk: (String) -> Bool
    @LocalState private var text = ""
    @LocalState private var hit: Int?
    @FocusState private var focused: Bool
    @LocalState private var keys = ComposerKeys()

    struct Chip: Identifiable {
        let title: String
        var primary = false
        let action: () -> Void
        var id: String { title }
    }

    var body: some View {
        let hits = findsItems ? matches : []
        VStack(alignment: .leading, spacing: 10) {
            if !hits.isEmpty {
                VStack(spacing: 2) {
                    ForEach(Array(hits.enumerated()), id: \.element.id) { n, i in
                        Button { openHit(i) } label: {
                            HStack(spacing: 11) {
                                IntentTile(intent: model.intent(i.intent), size: 24)
                                Text(i.title).font(.system(size: 14, weight: .medium)).foregroundStyle(Palette.label).lineLimit(1)
                                Spacer()
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .background(hit == n ? Palette.hairline : .clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(6)
                .background(Palette.list, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Palette.hairline, lineWidth: 0.5))
                .shadow(color: .black.opacity(0.25), radius: 18, y: 8)
            }
            if !chips.isEmpty {
                HStack(spacing: 6) {
                    ForEach(chips) { c in
                        Button(action: c.action) {
                            Text(c.title)
                                .font(.system(size: 12, weight: c.primary ? .semibold : .medium))
                                .foregroundStyle(c.primary ? Color.white : Palette.body)
                                .padding(.horizontal, 13)
                                .frame(height: 30)
                                .background(c.primary ? AnyShapeStyle(Palette.accentFill) : AnyShapeStyle(.clear), in: Capsule())
                                .background(c.primary ? Color.clear : Palette.list, in: Capsule())
                                .overlay(Capsule().strokeBorder(c.primary ? Color.clear : Palette.hairline, lineWidth: 1))
                                .shadow(color: .black.opacity(c.primary ? 0 : 0.12), radius: 6, y: 2)
                                .lineLimit(1)
                                .fixedSize()
                                .contentShape(Capsule())
                        }
                        .buttonStyle(PressScale())
                    }
                }
            }
            HStack(spacing: 10) {
                TextField("", text: $text, prompt: Text(hint).foregroundStyle(Palette.secondary), axis: .vertical)
                    .textFieldStyle(.plain)
                    .font(.system(size: 14))
                    .lineLimit(1...5)
                    .focused($focused)
                    .onSubmit(submit)
                    .onKeyPress(.downArrow) { step(1, hits) }
                    .onKeyPress(.upArrow) { step(-1, hits) }
                    .onChange(of: text) { hit = nil }
                    .accessibilityLabel(hint)
                Text("⌘K").font(.system(size: 12)).foregroundStyle(Palette.secondary).accessibilityHidden(true)
                Button(action: conversation?.streaming == true ? { conversation?.stop() } : submit) {
                    Image(systemName: conversation?.streaming == true ? "stop.fill" : "arrow.up")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(typed || conversation?.streaming == true ? Color.white : Palette.secondary)
                        .frame(width: 30, height: 30)
                        .background(typed || conversation?.streaming == true ? Palette.accentFill : Palette.label.opacity(0.07), in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(conversation?.streaming == true ? "Stop" : "Send")
            }
            .padding(.leading, 16)
            .padding(.trailing, 7)
            .frame(minHeight: 44)
            .siftGlass(in: RoundedRectangle(cornerRadius: 22, style: .continuous), reduceTransparency: reduceTransparency, frosted: true, wash: 0.75)
        }
        .onChange(of: model.composerFocus) { focused = true; model.composerFocusPending = false }
        // ⌘K from a page without a composer switches to Today first; this field did not exist when it was pressed.
        .onAppear {
            if model.composerFocusPending {
                model.composerFocusPending = false
                // The page has only just appeared: give its window a moment to take the field.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { focused = true }
            }
            keys.install()
            if text.isEmpty { text = conversation?.draft ?? "" }
        }
        .onDisappear { keys.remove(); conversation?.draft = text }
        .accessibilityElement(children: .contain)
        .onChange(of: focused) { keys.focused = focused }
        .onChange(of: text) { keys.handle = keyHandler(findsItems ? matches : []) }
        .onChange(of: hit) { keys.handle = keyHandler(findsItems ? matches : []) }
    }

    private var typed: Bool { !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    /// ↓ ↑ and ↩ over the found Items. The text view takes arrow keys before SwiftUI sees them, so they are read
    /// from the window's key events while this field has the keyboard.
    private func keyHandler(_ hits: [Item]) -> (NSEvent) -> Bool {
        { e in
            guard !hits.isEmpty, e.modifierFlags.intersection([.command, .option, .control]).isEmpty else { return false }
            switch e.keyCode {
            case 125: hit = min(hits.count - 1, (hit ?? -1) + 1); return true
            case 126: hit = hit.map { max(0, $0 - 1) }; return hit != nil
            case 36, 76:
                guard let h = hit, hits.indices.contains(h) else { return false }
                openHit(hits[h])
                return true
            default: return false
            }
        }
    }

    private var matches: [Item] {
        let q = text.trimmingCharacters(in: .whitespaces)
        guard q.count >= 2 else { return [] }
        return Array(model.library.search(q, in: model.items.filter { $0.status != .dropped }).prefix(5))
    }

    private func step(_ d: Int, _ hits: [Item]) -> KeyPress.Result {
        guard !hits.isEmpty else { return .ignored }
        hit = max(0, min(hits.count - 1, (hit ?? -1) + d))
        return .handled
    }

    private func submit() {
        let hits = findsItems ? matches : []
        if let h = hit, hits.indices.contains(h) { openHit(hits[h]); return }
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, onAsk(t) else { return }
        text = ""
    }

    private func openHit(_ i: Item) {
        text = ""
        hit = nil
        model.libraryChat = nil
        model.reveal(i.id)
    }
}

/// The composer docked at the bottom of a page, over a fade of the content colour.
struct ComposerDock<C: View>: View {
    @ViewBuilder var content: C
    var body: some View {
        content
            .frame(maxWidth: 600)
            .padding(.horizontal, 44)
            .padding(.bottom, 22)
            .frame(maxWidth: .infinity)
            // The fade covers the whole dock, chips included, and reaches above it, so no text reads through.
            .background {
                LinearGradient(stops: [.init(color: Palette.content.opacity(0), location: 0), .init(color: Palette.content, location: 0.35)],
                               startPoint: .top, endPoint: .bottom)
                    .padding(.top, -48)
                    .allowsHitTesting(false)
            }
    }
}

/// The library composer of a page (Today, an Intent's page, Done): asking opens the day's conversation over the page.
struct LibraryComposer: View {
    @Environment(AppModel.self) private var model
    let hint: String
    let origin: String

    var body: some View {
        let today = ChatHub.shared.conversation(for: .today)
        // Today's conversation opens again without asking anything. (Its last question as the chip read as a suggestion.)
        let chips = today.isEmpty ? [] : [Composer.Chip(title: "Back to chat") { model.libraryChat = .today }]
        ComposerDock {
            Composer(hint: hint, conversation: nil, findsItems: true, chips: chips) { text in
                let c = ChatHub.shared.conversation(for: .today)
                guard !c.streaming else { model.libraryChat = .today; return false }
                c.origin = origin
                model.libraryChat = .today
                return c.send(text)
            }
        }
    }
}

/// The day's library conversation, over the page it was asked from, with a way back.
struct LibraryChatPage: View {
    @Environment(AppModel.self) private var model
    let key: ChatKey

    var body: some View {
        let c = ChatHub.shared.conversation(for: key)
        VStack(spacing: 0) {
            ChatScroll(conversation: c) {
                VStack(alignment: .leading, spacing: 18) {
                    Button { model.libraryChat = nil } label: {
                        Label(c.origin, systemImage: "chevron.left").font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.accent)
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut(.cancelAction)
                    ConversationView(conversation: c)
                }
                .frame(maxWidth: 600, alignment: .leading)
                .padding(.horizontal, 48)
                .padding(.top, 56)
                .padding(.bottom, 130)
                .frame(maxWidth: .infinity)
            }
        }
        .background(Palette.content)
        .overlay(alignment: .bottom) {
            ComposerDock {
                Composer(hint: "Ask, or find something you saved", conversation: c, findsItems: true) { c.send($0) }
            }
        }
        .contextMenu { Button("Clear Conversation") { c.clear() } }
    }
}

/// A scroll view that follows the answer while the reader is at the bottom, and never pulls them down when they
/// scrolled up (CONTRACT §6).
struct ChatScroll<C: View>: View {
    let conversation: Conversation
    /// A library conversation opens at its end; an Item's page at the Item.
    var startAtBottom = true
    @ViewBuilder var content: C
    /// Follow the answer. Off only when the reader scrolls up themself: content that grows past the edge does not count.
    @LocalState private var follow = false
    @LocalState private var position = ScrollPosition(edge: .top)

    var body: some View {
        ScrollView {
            content
        }
        .scrollPosition($position)
        .scrollEdgeEffectStyle(.soft, for: .top)
        .onScrollGeometryChange(for: [CGFloat].self) { g in
            [g.contentOffset.y, g.contentSize.height - g.contentOffset.y - g.containerSize.height]
        } action: { old, new in
            // Only the reader moves the view up: an answer that grows leaves the offset where it is.
            if new[1] <= 2 { follow = true } else if new[0] < old[0] - 0.5 { follow = false } else if new[1] <= 40 { follow = true }
        }
        .onChange(of: conversation.entries.last?.text) { if follow { position.scrollTo(edge: .bottom) } }
        .onChange(of: conversation.entries.count) { if follow { position.scrollTo(edge: .bottom) } }
        // A message sent, or Start, always brings the answer into view; its last lines (Item buttons) too.
        .onChange(of: conversation.streaming) {
            if conversation.streaming { follow = true }
            if follow { position.scrollTo(edge: .bottom) }
        }
        .onAppear { if startAtBottom { position.scrollTo(edge: .bottom) } }
    }
}

/// The key monitor of one composer: live only while that composer's field has the keyboard.
@MainActor
final class ComposerKeys {
    var focused = false
    var handle: (NSEvent) -> Bool = { _ in false }
    private var monitor: Any?

    func install() {
        guard monitor == nil else { return }
        // Local monitors run on the main thread.
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            nonisolated(unsafe) let event = e
            let used = MainActor.assumeIsolated { () -> Bool in
                guard let self, self.focused, event.window == NSApp.keyWindow else { return false }
                return self.handle(event)
            }
            return used ? nil : event
        }
    }

    func remove() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }
}
