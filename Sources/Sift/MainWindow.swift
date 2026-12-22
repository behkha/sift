import AppKit
import SiftCore
import SwiftUI

/// What the sidebar can show. An Item's own page lies over one of them (AppModel.opened).
enum Section: Hashable {
    /// brief: a Recipe id or Brief.project.
    case month, untried, works, out, triage, brief(String), settings

    /// The app's own pages; the names from before the retest round still work. Intents and Briefs: AppModel.go(to:).
    init?(name: String) {
        switch name {
        case "month", "today": self = .month
        case "untried": self = .untried
        case "works", "done": self = .works
        case "out": self = .out
        case "triage": self = .triage
        case "settings": self = .settings
        default: return nil
        }
    }

    var title: String {
        switch self {
        case .month: "This month"
        case .untried: "Untried"
        case .works: "Works"
        case .out: "Ruled out"
        case .triage: "Triage"
        case .settings: "Settings"
        case .brief: "Brief"
        }
    }

    var symbol: String {
        switch self {
        case .month: "arrow.counterclockwise"
        case .untried: "circle.dashed"
        case .works: "checkmark.circle"
        case .out: "circle.slash"
        case .triage: "tray"
        case .settings: "gearshape"
        case .brief: "sparkle"
        }
    }
}

/// The main window: the sidebar, a page, and over it an Item's own page or the library chat.
struct MainWindow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        @Bindable var model = model
        let covered = model.libraryChat != nil
        NavigationSplitView {
            Sidebar().navigationSplitViewColumnWidth(min: 220, ideal: 232, max: 280)
        } detail: {
            ZStack {
                // The page stays under an open Item, so Back finds it where it was.
                page(model.section ?? .month)
                    .disabled(model.isCovered)
                    .accessibilityHidden(model.isCovered)
                if let item = model.openedItem {
                    ItemPage(item: item).id(item.id)
                        .disabled(covered)
                        .accessibilityHidden(covered)
                        .transition(.opacity)
                }
                if let key = model.libraryChat { LibraryChatPage(key: key).transition(.opacity) }
            }
            .animation(Motion.smooth(reduceMotion), value: model.opened?.id)
            .background(Palette.ground)
            .ignoresSafeArea(.container, edges: .top)
            // Over the composer where there is one, and over the pills of an Item's page. An answer given on its own page has its Undo in place.
            .overlay(alignment: .bottom) {
                if model.askingWords == nil || model.askingWords != model.opened?.id { NoteBar().padding(.bottom, model.openedItem != nil ? 142 : hasComposer ? 84 : 24) }
            }
        }
        .navigationSplitViewStyle(.balanced)
        .toolbar(removing: .title)
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        .frame(minWidth: 1000, minHeight: 620)
        .sheet(item: $model.editing) { RecipeEditor(draft: $0).environment(model) }
        .overlay {
            if let d = model.makingIntent {
                IntentMaker(draft: d).id(d.id).transition(.opacity)
            }
        }
        .preferredColorScheme(model.settings.appearance.colorScheme)
        .tint(Palette.ink)
        .background {
            // ⌘T opens Triage, ⌘N opens Capture, from anywhere in the window.
            Button("") { model.go(.triage) }.keyboardShortcut("t", modifiers: .command).hidden()
            Button("") { CaptureController.shared.show() }.keyboardShortcut("n", modifiers: .command).hidden()
            Button("") { model.focusComposer() }.keyboardShortcut("k", modifiers: .command).hidden()
        }
    }

    private var hasComposer: Bool {
        if model.isCovered { return true }
        return switch model.section ?? .month {
        case .month, .untried, .works, .out: true
        case .triage, .brief, .settings: false
        }
    }

    @ViewBuilder
    private func page(_ section: Section) -> some View {
        switch section {
        case .month: MonthPage()
        case .untried: UntriedPage()
        case .works: WorksPage()
        case .out: OutPage()
        case .triage:
            // The same one-card Triage as the menu bar, centred in the window.
            TriagePanel(inWindow: true).frame(maxWidth: .infinity, maxHeight: .infinity)
        case .brief(let kind): BriefView(kind: kind).id(kind)
        case .settings: SettingsView()
        }
    }
}

struct Sidebar: View {
    @Environment(AppModel.self) private var model
    @FocusState private var focused: Bool

    var body: some View {
        // The list ends above Settings and the keys, so a long sidebar scrolls instead of running under them.
        VStack(spacing: 0) {
            List {
                Group {
                    row(.month)
                    row(.untried, count: model.untried.count)
                    row(.works, count: model.works.count)
                    row(.out, count: model.noes.count)
                    row(.triage, count: model.triage.count)
                    briefsHeader
                    ForEach(model.recipes) { r in
                        row(.brief(r.id), title: r.name).contextMenu { menu(r) }
                    }
                    .onMove { model.moveRecipes(from: $0, to: $1) }
                    if model.latest(Brief.project) != nil { row(.brief(Brief.project), title: "Project briefs") }
                }
                // The system's sidebar margin and this come to the mockup's 10.
                .listRowInsets(EdgeInsets(top: 0, leading: -6, bottom: 0, trailing: -6))
                .listRowSeparator(.hidden)
            }
            .listStyle(.sidebar)
            .focusable()
            .focusEffectDisabled()
            .focused($focused)
            .onKeyPress(.downArrow) { move(1); return .handled }
            .onKeyPress(.upArrow) { move(-1); return .handled }
            VStack(spacing: 0) {
                row(.settings)
                ShortcutKey()
            }
            .padding(.horizontal, 10)
            .padding(.bottom, 14)
        }
    }

    /// Every row in order, for the arrow keys.
    private var order: [Section] {
        [.month, .untried, .works, .out, .triage] + model.recipes.map { .brief($0.id) }
            + (model.latest(Brief.project) != nil ? [.brief(Brief.project)] : []) + [.settings]
    }

    private func move(_ d: Int) {
        let i = order.firstIndex(of: model.section ?? .month) ?? 0
        model.go(order[max(0, min(order.count - 1, i + d))])
    }

    private var briefsHeader: some View {
        HStack {
            Text("Briefs").font(.system(size: 13)).foregroundStyle(Palette.ink3).accessibilityAddTraits(.isHeader)
            Spacer()
            Button { model.newRecipe() } label: { Image(systemName: "plus").font(.system(size: 13)).frame(width: 24, height: 24).contentShape(Rectangle()) }
                .buttonStyle(.plain)
                .foregroundStyle(Palette.ink3)
                .help("New Brief")
                .accessibilityLabel("New Brief")
        }
        .padding(.leading, 10)
        .padding(.trailing, 5)
        .padding(.top, 16)
        .padding(.bottom, 2)
    }

    @ViewBuilder
    private func menu(_ r: Recipe) -> some View {
        let i = model.recipes.firstIndex { $0.id == r.id } ?? 0
        Button("Edit…") { model.editing = RecipeDraft(recipe: r, isNew: false) }
        Divider()
        Button("Move Up") { model.moveRecipes(from: [i], to: i - 1) }.disabled(i == 0)
        Button("Move Down") { model.moveRecipes(from: [i], to: i + 2) }.disabled(i == model.recipes.count - 1)
        Divider()
        Button("Delete") { model.delete(r) }
    }

    private func row(_ s: Section, title: String? = nil, count: Int = 0) -> some View {
        let on = model.section == s
        return Button { model.go(s); focused = true } label: {
            HStack(spacing: 10) {
                Image(systemName: s.symbol).font(.system(size: 15)).frame(width: 20).accessibilityHidden(true)
                Text(title ?? s.title).fontWeight(on ? .medium : .regular).lineLimit(1)
                Spacer(minLength: 0)
                if s == .settings, model.sorterNeedsSettings {
                    Image(systemName: "exclamationmark.circle").accessibilityLabel("Claude needs attention")
                }
                if count > 0 { Text("\(count)").font(.system(size: 13)).foregroundStyle(Palette.ink3).monospacedDigit() }
            }
            .font(.system(size: 15))
            .foregroundStyle(on ? Palette.ink : Palette.ink2)
            .padding(.horizontal, 10)
            .frame(height: 36)
            .background(on ? Palette.sideRow : .clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// What just happened to one Item or Brief, with Undo; for a dropped one also "Why not?" (CONTRACT §4). An ink pill at the
/// foot of the window, and of the menu bar panel.
struct NoteBar: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var width: CGFloat = 560
    @FocusState private var focused: Bool

    var body: some View {
        @Bindable var model = model
        if let note = model.undo {
            HStack(spacing: 14) {
                Text(note.message).fontWeight(.medium).lineLimit(1)
                    .frame(maxWidth: note.whyNot == nil ? .infinity : width * 0.42, alignment: .leading)
                    .fixedSize(horizontal: note.whyNot != nil && note.message.count < 26, vertical: false)
                if note.whyNot != nil {
                    Rectangle().fill(Palette.ground.opacity(0.35)).frame(width: 1.5, height: 20)
                    TextField("", text: $model.whyNot)
                        .textFieldStyle(.plain)
                        .foregroundStyle(Palette.ground)
                        .tint(Palette.ground)
                        // A field draws its own prompt in the system's grey, unreadable on ink.
                        .overlay(alignment: .leading) {
                            if model.whyNot.isEmpty { Text("Why not?").foregroundStyle(Palette.ground.opacity(0.75)).allowsHitTesting(false).accessibilityHidden(true) }
                        }
                        .focused($focused)
                        .onSubmit { model.closeNote() }
                        .onChange(of: focused) { model.whyNotFocused = focused }
                        .environment(\.layoutDirection, model.whyNot.startsRightToLeft ? .rightToLeft : .leftToRight)
                        .accessibilityLabel("Why not?")
                }
                Button("Undo") { model.undoNote() }
                    .buttonStyle(.plain)
                    .fontWeight(.medium)
                    .padding(.vertical, 10)
                    .contentShape(Rectangle())
            }
            .font(.system(size: 15))
            .foregroundStyle(Palette.ground)
            .padding(.horizontal, 20)
            .frame(maxWidth: width)
            .frame(height: 48)
            .background(Palette.ink, in: Capsule())
            .shadow(color: .black.opacity(0.18), radius: 16, y: 10)
            .padding(.horizontal, 16)
            .id(note.id)
            .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: 8)))
            .accessibilityElement(children: .contain)
        }
    }
}

/// The ways in, pinned under the sidebar so they are never forgotten.
struct ShortcutKey: View {
    private let keys = [("⌥Space", "Capture, any app"), ("⌘K", "Ask or find")]

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            ForEach(keys, id: \.0) { key, label in
                HStack(spacing: 0) {
                    Text(key).fontWeight(.medium).foregroundStyle(Palette.ink2).frame(width: 58, alignment: .leading)
                    Text(label).foregroundStyle(Palette.ink3)
                }
                .font(.system(size: 12))
                .frame(height: 17)
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.horizontal, 10)
        .padding(.top, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .top) { Hairline() }
        .padding(.top, 8)
    }
}
