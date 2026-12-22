import SiftCore
import SwiftUI

/// Untried (mockup "One list"): everything saved and not finished, Intents as chips. "All" holds what can be tried; an
/// Intent whose Items are only kept (Know, Reference) shows its own under its chip.
struct UntriedPage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let items = model.items(for: .untried)
        ListPage(items: items, hint: "Ask about these", origin: model.intent(model.chip)?.name ?? "Untried") {
            PageTitle(text: "Untried", count: model.untried.count).frame(height: 40)
            chips
        } row: { i, on in
            TryRow(item: i, named: true, on: on, open: { model.show(i, in: items) }, start: { model.startItem(i, in: items) })
        }
    }

    private var chips: some View {
        HStack(spacing: 6) {
            // Too many for the width: they scroll, and + stays in reach.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 6) { all; more }
                HStack(spacing: 6) { ScrollView(.horizontal) { all }.scrollIndicators(.hidden); more }
            }
            if let i = model.intent(model.chip) {
                Spacer(minLength: 0)
                DiscButton("pencil", "Edit \(i.name)", size: 36) { model.editIntent(i) }
            }
        }
    }

    private var all: some View {
        HStack(spacing: 6) {
            chip(nil, icon: nil, name: "All", count: nil)
            ForEach(model.intents) { i in
                let n = model.open(i.id).count
                if n > 0 || model.chip == i.id { chip(i, icon: i.icon, name: i.name, count: n) }
            }
        }
    }

    private func chip(_ intent: Intent?, icon: String?, name: String, count: Int?) -> some View {
        let on = model.chip == intent?.id
        return Button { model.chip = intent?.id } label: {
            HStack(spacing: 7) {
                if let icon { IntentGlyph(icon: icon, size: 14) }
                Text(name).fontWeight(.medium).lineLimit(1).fixedSize()
                if let count { Text("\(count)").opacity(0.7).monospacedDigit() }
            }
            .font(.system(size: 14))
            .foregroundStyle(on ? Palette.onCommit : Palette.ink2)
            .padding(.horizontal, 14)
            .frame(height: 36)
            .background(on ? Palette.commit : Palette.block, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(PressScale())
        .accessibilityLabel(count.map { "\(name), \($0)" } ?? name)
        .accessibilityAddTraits(on ? .isSelected : [])
        .contextMenu {
            if let i = intent {
                let n = model.intents.firstIndex { $0.id == i.id } ?? 0
                Button("Edit…") { model.editIntent(i) }
                Divider()
                Button("Move Left") { model.moveIntents(from: [n], to: n - 1) }.disabled(n == 0)
                Button("Move Right") { model.moveIntents(from: [n], to: n + 2) }.disabled(n == model.intents.count - 1)
                Divider()
                Button("Delete") { model.delete(i) }.disabled(model.intents.count < 2)
            }
        }
    }

    /// New Intent, and the ones that hold nothing now.
    private var more: some View {
        Menu {
            Button("New Intent…") { model.newIntent() }
            let empty = model.intents.filter { model.open($0.id).isEmpty && $0.id != model.chip }
            if !empty.isEmpty {
                Divider()
                ForEach(empty) { i in Button(i.name) { model.chip = i.id } }
            }
        } label: { Disc(symbol: "plus", size: 36) }
            .menuStyle(.button)
            .menuIndicator(.hidden)
            .buttonStyle(.plain)
            .fixedSize()
            .help("New Intent")
            .accessibilityLabel("New Intent, and empty ones")
    }
}

/// A page that is one list of Items: its head, its rows, and the keys: ↑ ↓ choose, ↩ opens, ⌫ drops.
struct ListPage<Head: View, Row: View>: View {
    @Environment(AppModel.self) private var model
    let items: [Item]
    let hint: String
    let origin: String
    @ViewBuilder var head: Head
    @ViewBuilder var row: (Item, Bool) -> Row
    @LocalState private var cursor = ListCursor()
    @FocusState private var focused: Bool

    var body: some View {
        ScrollViewReader { proxy in
            PageScroll {
                head
                if !items.isEmpty {
                    RowBlock(items) { i in
                        row(i, i.id == cursor.id).contextMenu { ItemMenu(item: i) }
                    }
                }
            }
            .listKeys(items, cursor, focused: $focused, proxy: proxy)
        }
        .overlay(alignment: .bottom) { LibraryComposer(hint: hint, origin: origin) }
    }
}

/// What a right click on an Item offers, by its state.
struct ItemMenu: View {
    @Environment(AppModel.self) private var model
    let item: Item

    var body: some View {
        if let u = item.url { Button("Open Source") { model.openSource(u) } }
        switch item.state {
        case .untried, .triage:
            Menu("Move to") { ForEach(model.intents) { i in Button(i.name) { model.accept(item, as: i.id) }.disabled(i.id == item.intent) } }
            Button("Drop") { model.drop(item) }
        case .works:
            if model.intent(item.intent) != nil { Button("Untried Again") { model.reopen(item) } }
            Button("No") { model.give(item, .no) }
        case .no: Button("Never") { model.give(item, .never) }
        default: EmptyView()
        }
        Divider()
        Button("Delete") { model.delete(item) }
    }
}

/// The row the arrow keys are on. A class, because SwiftUI keeps the first closure given to onKeyPress: what it reads must
/// be the list as it is now, not as it was when the page appeared.
@MainActor
@Observable
final class ListCursor {
    var id: String?
    @ObservationIgnored fileprivate var ids: [String] = []

    fileprivate func move(_ d: Int) {
        guard !ids.isEmpty else { return }
        let i = id.flatMap { ids.firstIndex(of: $0) } ?? (d > 0 ? -1 : ids.count)
        id = ids[max(0, min(ids.count - 1, i + d))]
    }

    fileprivate func open() {
        let model = AppModel.shared
        guard let id, ids.contains(id), let item = model.item(id) else { return }
        model.show(item, in: ids.compactMap { model.item($0) })
    }

    fileprivate func drop() -> Bool {
        let model = AppModel.shared
        guard let id, let n = ids.firstIndex(of: id), let item = model.item(id), item.state == .untried else { return false }
        self.id = ids.indices.contains(n + 1) ? ids[n + 1] : n > 0 ? ids[n - 1] : nil
        model.drop(item)
        return true
    }
}

/// A page's keys reach it from any field on it: while the caret is in one, they are the field's.
@MainActor
enum Typing {
    static var now: Bool { ((NSApp.keyWindow ?? WindowOpener.shared.mainWindow).firstResponder as? NSTextView)?.isEditable ?? false }
}

/// A page stays mounted under an open Item, so its onAppear does not run again on the way back: it takes the keys back here.
private struct KeysComeBack: ViewModifier {
    @Environment(AppModel.self) private var model
    var focused: FocusState<Bool>.Binding

    func body(content: Content) -> some View {
        content
            .onChange(of: model.isCovered) {
                guard !model.isCovered, !model.whyNotFocused, model.askingWords == nil else { return }
                // After this update: until then the page is still disabled and cannot take focus.
                DispatchQueue.main.async { focused.wrappedValue = true }
            }
            .onChange(of: model.keysBack) {
                guard !model.isCovered else { return }
                DispatchQueue.main.async { focused.wrappedValue = true }
            }
    }
}

extension View {
    func keysComeBack(_ focused: FocusState<Bool>.Binding) -> some View { modifier(KeysComeBack(focused: focused)) }

    /// ↑ ↓ choose a row, ↩ opens it, ⌫ drops something untried. Works for any list of Items on a page.
    func listKeys(_ items: [Item], _ cursor: ListCursor, focused: FocusState<Bool>.Binding, proxy: ScrollViewProxy) -> some View {
        focusable()
            .focusEffectDisabled()
            .focused(focused)
            .onAppear { focused.wrappedValue = true }
            .keysComeBack(focused)
            .onChange(of: items.map(\.id), initial: true) { cursor.ids = items.map(\.id) }
            .onChange(of: cursor.id) { if let id = cursor.id { proxy.scrollTo(id) } }
            .onKeyPress(.downArrow) { if Typing.now { return .ignored }; cursor.move(1); return .handled }
            .onKeyPress(.upArrow) { if Typing.now { return .ignored }; cursor.move(-1); return .handled }
            .onKeyPress(.return) { if Typing.now { return .ignored }; cursor.open(); return .handled }
            // ⌫ arrives as DEL (0x7F) on macOS.
            .onKeyPress(phases: .down) { press in
                guard ["\u{7F}", "\u{08}"].contains(press.characters) || press.key == .deleteForward, press.modifiers.isEmpty, !Typing.now else { return .ignored }
                return cursor.drop() ? .handled : .ignored
            }
    }
}
