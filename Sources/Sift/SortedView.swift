import AppKit
import SiftCore
import SwiftUI

/// One Intent in the main window: its page (IntentPage.dc.html) until an Item is opened, then the list on the left
/// and the Item on the right (ChatPage.dc.html). Esc, or the list's header, goes back to the page.
struct IntentSection: View {
    @Environment(AppModel.self) private var model
    let id: String
    @Binding var selected: String?

    var body: some View {
        let intent = model.intent(id)
        let items = model.open(id)
        if let sel = selected, let item = model.item(sel) {
            HStack(spacing: 0) {
                ItemList(intent: intent, title: intent?.name ?? id, items: items, selected: $selected) { selected = nil }
                    .frame(width: 290)
                    .background(Palette.list)
                    .overlay(alignment: .trailing) { Rectangle().fill(Palette.hairline.opacity(0.8)).frame(width: 0.5) }
                ItemDetail(item: item)
                    .id(item.id)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .background(Palette.content)
            }
            .onExitCommand { selected = nil }
        } else {
            IntentPage(intent: intent, id: id, items: items) { selected = $0 }
        }
    }
}

/// An Intent's page: a header painted in its colour, then one row per open Item with its next step and a quiet Start.
struct IntentPage: View {
    @Environment(AppModel.self) private var model
    let intent: Intent?
    let id: String
    let items: [Item]
    var open: (String) -> Void
    @LocalState private var current: String?
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 0) {
            header
            if items.isEmpty {
                // Its own icon, in its colour: an empty Intent is not "all done".
                VStack(spacing: 8) {
                    IntentGlyph(icon: intent?.icon ?? "questionmark", size: 36).foregroundStyle(Palette.tint(intent))
                    Text("Nothing in \(intent?.name ?? id)").font(.system(size: 15, weight: .semibold)).foregroundStyle(Palette.label)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                list
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Palette.content)
        .overlay(alignment: .bottom) { LibraryComposer(hint: "Ask about these", origin: intent?.name ?? id) }
    }

    private var header: some View {
        let c = intent?.color ?? .gray
        return HStack(spacing: 18) {
            IntentGlyph(icon: intent?.icon ?? "questionmark", size: 46, weight: .light)
                .frame(minWidth: 54)
            Text(intent?.name ?? id)
                .font(.system(size: 44, weight: .bold))
                .tracking(-1.2)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            Spacer(minLength: 12)
            if let intent {
                Button { model.editIntent(intent) } label: {
                    Image(systemName: "pencil")
                        .font(.system(size: 16, weight: .medium))
                        .frame(width: 36, height: 36)
                        .background(Color.black.opacity(0.14), in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help("Edit \(intent.name)")
                .accessibilityLabel("Edit \(intent.name)")
            }
        }
        .foregroundStyle(Palette.ink(on: c))
        .padding(.horizontal, 56)
        .padding(.top, 58)
        .padding(.bottom, 26)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.tint(c))
        .accessibilityElement(children: .contain)
    }

    private var list: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(items) { item in
                        IntentPageRow(item: item, canStart: intent?.canStart == true, on: item.id == current,
                                      open: { open(item.id) },
                                      start: { model.startItem(item); open(item.id) })
                            .id(item.id)
                    }
                }
                .padding(.horizontal, 56)
                .padding(.top, 10)
                .padding(.bottom, 110)
            }
            .scrollEdgeEffectStyle(.soft, for: .top)
            .focusable()
            .focusEffectDisabled()
            .focused($focused)
            .onAppear { focused = true }
            .onKeyPress(.downArrow) { move(1, proxy); return .handled }
            .onKeyPress(.upArrow) { move(-1, proxy); return .handled }
            .onKeyPress(.return) {
                guard let c = current ?? items.first?.id else { return .ignored }
                open(c)
                return .handled
            }
            // ⌫ arrives as DEL (0x7F) on macOS.
            .onKeyPress(phases: .down) { press in
                guard ["\u{7F}", "\u{08}"].contains(press.characters) || press.key == .deleteForward, press.modifiers.isEmpty,
                      let id = current, let item = items.first(where: { $0.id == id }) else { return .ignored }
                let i = items.firstIndex { $0.id == id } ?? 0
                current = (items.indices.contains(i + 1) ? items[i + 1] : i > 0 ? items[i - 1] : nil)?.id
                model.delete(item)
                return .handled
            }
        }
    }

    private func move(_ d: Int, _ proxy: ScrollViewProxy) {
        guard !items.isEmpty else { return }
        let i = current.flatMap { c in items.firstIndex { $0.id == c } } ?? (d > 0 ? -1 : items.count)
        let next = items[max(0, min(items.count - 1, i + d))].id
        current = next
        proxy.scrollTo(next)
    }
}

/// `do` (else the title), the title under it when `do` is shown, minutes and a quiet Start. Without a Start text:
/// title and source only.
struct IntentPageRow: View {
    let item: Item
    let canStart: Bool
    let on: Bool
    var open: () -> Void
    var start: () -> Void
    @LocalState private var hovering = false

    var body: some View {
        let showStep = canStart && !item.step.isEmpty
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(showStep ? item.step : item.title)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Palette.label)
                    .lineLimit(2)
                    .direction(of: showStep ? item.step : item.title)
                Text(showStep ? item.title : ItemRow.source(item))
                    .font(.system(size: 13))
                    .foregroundStyle(Palette.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if canStart {
                if let m = item.minutes { Text(Self.minutes(m)).font(.system(size: 13)).foregroundStyle(Palette.secondary).monospacedDigit() }
                QuietButton(item.started == nil ? "Start" : "Continue", action: start)
            }
        }
        .padding(.vertical, 15)
        .padding(.horizontal, 10)
        .background(on || hovering ? Palette.hairline.opacity(on ? 0.9 : 0.5) : .clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .padding(.horizontal, -10)
        .contentShape(Rectangle())
        .overlay(alignment: .bottom) { Hairline() }
        .onTapGesture(perform: open)
        .onHover { hovering = $0 }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        // Pressing the row opens it. Without this, the combined row takes over its button's action and starts Claude.
        .accessibilityAction(.default, open)
        .accessibilityAction(named: canStart ? "Start" : "Open", canStart ? start : open)
    }

    /// "15 min", "1 hr", "2 hr".
    static func minutes(_ m: Int) -> String { m >= 60 ? "\(m / 60) hr" : "\(m) min" }
}

/// The quiet button of the mockups: a pill on the field colour.
struct QuietButton: View {
    let title: String
    var big = false
    var action: () -> Void

    init(_ title: String, big: Bool = false, action: @escaping () -> Void) {
        self.title = title; self.big = big; self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Palette.label)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, big ? 18 : 14)
                .frame(height: big ? 36 : 30)
                .background(Palette.label.opacity(0.07), in: Capsule())
                .overlay(Capsule().strokeBorder(Palette.hairline, lineWidth: 0.5))
                .contentShape(Capsule())
        }
        .buttonStyle(PressScale())
    }
}

/// The one filled button on a surface (the mockups' accent fill, or an Intent's colour).
struct FilledButton: View {
    let title: String
    var color: Color = Palette.accentFill
    var ink: Color = .white
    var big = false
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(ink)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, big ? 18 : 14)
                .frame(height: big ? 36 : 30)
                .background(color, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(PressScale())
    }
}

struct EmptyDetail: View {
    let title: String
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "checkmark.circle").font(.system(size: 36)).foregroundStyle(Palette.green)
            Text("Nothing in \(title)").font(.system(size: 15, weight: .semibold)).foregroundStyle(Palette.label)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// The list beside an open Item: the Intent's tile and name (click goes back to its page), search, the Items.
struct ItemList: View {
    let intent: Intent?
    let title: String
    /// Drawn in place of an Intent's tile (Done).
    var symbol: String? = nil
    let items: [Item]
    @Binding var selected: String?
    var back: () -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @FocusState private var listFocused: Bool
    @FocusState private var searchFocused: Bool
    @LocalState private var query = ""
    @LocalState private var searching = false

    var body: some View {
        let shown = filtered(items)
        VStack(spacing: 0) {
            HStack(spacing: 9) {
                Button(action: back) {
                    HStack(spacing: 9) {
                        if let symbol { Image(systemName: symbol).font(.system(size: 22)).foregroundStyle(Palette.green) }
                        else { IntentTile(intent: intent, size: 24) }
                        Text(title)
                            .font(.system(size: 20, weight: .bold))
                            .tracking(-0.2)
                            .foregroundStyle(Palette.label)
                            .lineLimit(1)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Back to \(title)")
                .accessibilityLabel("Back to \(title)")
                Spacer(minLength: 4)
                search
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 10)
            // The list's scroll view reaches up under the title bar: without this it takes the header's clicks.
            .zIndex(1)

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(shown) { item in
                            ItemRow(item: item, on: item.id == selected)
                                .id(item.id)
                                .onTapGesture { selected = item.id; listFocused = true }
                                .accessibilityAction { selected = item.id }
                                .contextMenu {
                                    if let s = item.url, let u = URL(string: s) { Button("Open Source") { NSWorkspace.shared.open(u) } }
                                    Button("Delete") { model.delete(item) }
                                }
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.bottom, 12)
                }
                .scrollEdgeEffectStyle(.soft, for: .top)
                .focusable()
                .focusEffectDisabled()
                .focused($listFocused)
                .onAppear { proxy.scrollTo(selected) }
                .onKeyPress(.downArrow) { move(1, shown, proxy); return .handled }
                .onKeyPress(.upArrow) { move(-1, shown, proxy); return .handled }
                .onKeyPress(phases: .down) { press in
                    guard ["\u{7F}", "\u{08}"].contains(press.characters) || press.key == .deleteForward, press.modifiers.isEmpty,
                          let id = selected, let item = shown.first(where: { $0.id == id }) else { return .ignored }
                    let i = shown.firstIndex { $0.id == id } ?? 0
                    selected = (shown.indices.contains(i + 1) ? shown[i + 1] : i > 0 ? shown[i - 1] : nil)?.id
                    model.delete(item)
                    return .handled
                }
            }
        }
    }

    private func filtered(_ items: [Item]) -> [Item] {
        let q = query.trimmingCharacters(in: .whitespaces)
        return q.isEmpty ? items : model.library.search(q, in: items)
    }

    private func move(_ d: Int, _ items: [Item], _ proxy: ScrollViewProxy) {
        guard !items.isEmpty else { return }
        let i = items.firstIndex { $0.id == selected } ?? 0
        let next = items[max(0, min(items.count - 1, i + d))].id
        selected = next
        proxy.scrollTo(next)
    }

    @ViewBuilder
    private var search: some View {
        if searching || !query.isEmpty {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").font(.system(size: 11, weight: .medium))
                TextField("Search", text: $query)
                    .textFieldStyle(.plain)
                    .frame(width: 90)
                    .foregroundStyle(Palette.label)
                    .focused($searchFocused)
                    .onExitCommand { query = ""; searching = false }
            }
            .font(.system(size: 12))
            .foregroundStyle(Palette.secondary)
            .padding(.horizontal, 12)
            .frame(height: 30)
            .siftGlass(in: Capsule(), reduceTransparency: reduceTransparency)
            .onAppear { searchFocused = true }
        } else {
            Button { searching = true } label: {
                Image(systemName: "magnifyingglass").font(.system(size: 15)).foregroundStyle(Palette.secondary).frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
            .help("Search")
            .accessibilityLabel("Search")
        }
    }
}

struct ItemRow: View {
    let item: Item
    let on: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                Text(item.kind.title).fontWeight(.semibold)
                Text(item.source == .web ? (item.displayURL ?? "Web") : item.source.title).lineLimit(1)
            }
            .font(.system(size: 11))
            .foregroundStyle(on ? Color.white : Palette.secondary)
            Text(item.title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(on ? Color.white : Palette.label)
                .lineSpacing(1)
                .lineLimit(2)
                .direction(of: item.title)
            let sub = item.why.isEmpty ? (item.status == .new ? "Sorting…" : "") : item.why
            if !sub.isEmpty {
                Text(sub)
                    .font(.system(size: 12))
                    .foregroundStyle(on ? Color.white : Palette.secondary)
                    .lineSpacing(1)
                    .lineLimit(2)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(on ? Palette.accentFill : Color.clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? [.isSelected, .isButton] : .isButton)
    }

    /// "Repo on GitHub", "Post by @someone", "thinkui.xyz", "Idea".
    static func source(_ i: Item) -> String {
        switch i.source {
        case .you: i.kind.title
        case .x: i.author.map { "\(i.kind.title) by \($0)" } ?? "\(i.kind.title) on X"
        case .github: "\(i.kind.title) on GitHub"
        case .web: i.displayURL ?? i.kind.title
        }
    }

    /// "2h", "Yesterday", "3d".
    static func when(_ d: Date) -> String {
        let s = Date().timeIntervalSince(d)
        if s < 3600 { return "\(max(1, Int(s / 60)))m" }
        if s < 86400 && Calendar.current.isDateInToday(d) { return "\(Int(s / 3600))h" }
        if Calendar.current.isDateInYesterday(d) { return "Yesterday" }
        return "\(max(1, Int(s / 86400)))d"
    }
}
