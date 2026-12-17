import AppKit
import SiftCore
import SwiftUI

/// What the sidebar can show.
enum Section: Hashable {
    /// An Intent by its id; `brief` by its Recipe id.
    case today, triage, done, intent(String), brief(String), settings

    /// The app's own pages. Intents and Briefs are looked up in `AppModel.section(named:)`.
    init?(name: String) {
        switch name {
        case "today": self = .today
        case "triage": self = .triage
        case "done": self = .done
        case "settings": self = .settings
        default: return nil
        }
    }
}

/// Main window: Today home (Today.dc.html) and a three-pane view per Intent (Main.dc.html).
struct MainWindow: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        let section = model.section
        NavigationSplitView {
            // Choosing an Intent in the sidebar shows its page, not the Item last open in it.
            Sidebar(section: Binding(get: { model.section }, set: { s in
                if let s, s == .done || { if case .intent = s { true } else { false } }() { model.selection[s] = nil }
                model.libraryChat = nil
                model.openedBrief = nil
                model.section = s
            }))
                .navigationSplitViewColumnWidth(min: 220, ideal: 232, max: 280)
        } detail: {
            Group {
                switch section ?? .today {
                case .today:
                    TodayView(go: { model.section = $0 })
                case .triage:
                    // The same one-card Triage as the menu bar, centred in the window.
                    TriagePanel(inWindow: true)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                case .done:
                    DoneSection(selected: Binding(get: { model.selection[.done] }, set: { model.selection[.done] = $0 }))
                case .brief(let kind):
                    BriefView(kind: kind).id(kind)
                case .settings:
                    SettingsView()
                case .intent(let id):
                    IntentSection(id: id, selected: Binding(
                        get: { model.selection[.intent(id)] }, set: { model.selection[.intent(id)] = $0 }))
                }
            }
            // Under an open library conversation the page is out of reach: ⌘K must not focus its hidden field.
            .disabled(model.libraryChat != nil)
            .accessibilityHidden(model.libraryChat != nil)
            .overlay {
                if let key = model.libraryChat { LibraryChatPage(key: key).transition(.opacity) }
            }
            .background(Palette.content)
            .ignoresSafeArea(.container, edges: .top)
            // Above the composer dock and its chips.
            .overlay(alignment: .bottom) { UndoBar().padding(.bottom, 150) }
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
        .background {
            // ⌘T opens Triage, ⌘N opens Capture, from anywhere in the window.
            Button("") { model.section = .triage }.keyboardShortcut("t", modifiers: .command).hidden()
            Button("") { CaptureController.shared.show() }.keyboardShortcut("n", modifiers: .command).hidden()
            Button("") { model.focusComposer() }.keyboardShortcut("k", modifiers: .command).hidden()
        }
    }
}

struct Sidebar: View {
    @Environment(AppModel.self) private var model
    @Binding var section: Section?

    var body: some View {
        // The list ends above Settings and the keys, so a long sidebar scrolls instead of running under them.
        VStack(spacing: 0) {
        List(selection: $section) {
            row(.today, symbol: "calendar", tint: Palette.problem)
            row(.triage, symbol: "tray", tint: Palette.accent, count: model.triage.count, strong: true)
            row(.done, symbol: "checkmark.circle", tint: Palette.green)
            SwiftUI.Section {
                header("Intents", add: "New Intent") { model.newIntent() }
                ForEach(model.intents) { i in
                    intentRow(i)
                }
                .onMove { model.moveIntents(from: $0, to: $1) }
            }
            SwiftUI.Section {
                header("Briefs", add: "New Brief") { model.newRecipe() }
                ForEach(model.recipes) { r in
                    row(.brief(r.id), title: r.name, symbol: "sparkle", tint: Palette.brief)
                        .contextMenu {
                            Button("Edit…") { model.editing = RecipeDraft(recipe: r, isNew: false) }
                            Divider()
                            let i = model.recipes.firstIndex { $0.id == r.id } ?? 0
                            Button("Move Up") { model.moveRecipes(from: [i], to: i - 1) }.disabled(i == 0)
                            Button("Move Down") { model.moveRecipes(from: [i], to: i + 2) }.disabled(i == model.recipes.count - 1)
                            Divider()
                            Button("Delete") { model.delete(r) }
                        }
                }
                .onMove { model.moveRecipes(from: $0, to: $1) }
                if model.latest(Brief.project) != nil {
                    row(.brief(Brief.project), title: "Project briefs", symbol: "sparkle", tint: Palette.brief)
                }
            }
        }
        .listStyle(.sidebar)
        settingsRow
        ShortcutKey()
        }
    }

    /// A row, not a section header: a header is one button that folds the list, + included.
    private func header(_ title: String, add: String, _ action: @escaping () -> Void) -> some View {
        HStack {
            Text(title).font(.system(size: 11, weight: .semibold)).foregroundStyle(Palette.secondary).accessibilityAddTraits(.isHeader)
            Spacer()
            Button(action: action) { Image(systemName: "plus").frame(width: 22, height: 18).contentShape(Rectangle()) }
                .buttonStyle(.plain)
                .help(add)
                .accessibilityLabel(add)
        }
        .selectionDisabled()
    }

    /// An Intent: its coloured tile, name and open count (SideList.dc.html).
    private func intentRow(_ i: Intent) -> some View {
        let n = model.intents.firstIndex { $0.id == i.id } ?? 0
        let count = model.open(i.id).count
        return Label {
            HStack {
                Text(i.name).lineLimit(1)
                Spacer()
                if count > 0 { Text("\(count)").font(.system(size: 12)).foregroundStyle(section == .intent(i.id) ? Palette.body : Palette.secondary).monospacedDigit() }
            }
        } icon: {
            IntentTile(intent: i, size: 20)
        }
        .tag(Section.intent(i.id))
        .accessibilityLabel(count > 0 ? "\(i.name), \(count)" : i.name)
        .contextMenu {
            Button("Edit…") { model.editIntent(i) }
            Divider()
            Button("Move Up") { model.moveIntents(from: [n], to: n - 1) }.disabled(n == 0)
            Button("Move Down") { model.moveIntents(from: [n], to: n + 2) }.disabled(n == model.intents.count - 1)
            Divider()
            Button("Delete") { model.delete(i) }.disabled(model.intents.count < 2)
        }
    }

    private var settingsRow: some View {
        let on = section == .settings
        return Button { section = .settings } label: {
            HStack(spacing: 8) {
                Image(systemName: "gearshape").foregroundStyle(Palette.secondary).frame(width: 18)
                Text("Settings")
                Spacer()
                if model.sorterNeedsSettings {
                    Image(systemName: "exclamationmark.circle.fill").foregroundStyle(Palette.warning).accessibilityLabel("Claude needs attention")
                }
            }
            .font(.system(size: 13))
            .foregroundStyle(Palette.label)
            .padding(.horizontal, 8)
            .frame(height: 30)
            .background(on ? Color.primary.opacity(0.1) : .clear, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private static func title(_ s: Section) -> String {
        switch s {
        case .today: "Today"
        case .triage: "Triage"
        case .done: "Done"
        case .settings: "Settings"
        default: ""
        }
    }

    private func row(_ s: Section, title: String? = nil, symbol: String, tint: Color, count: Int? = nil, strong: Bool = false) -> some View {
        Label {
            HStack {
                Text(title ?? Self.title(s)).lineLimit(1)
                Spacer()
                if let count, count > 0 {
                    Text("\(count)")
                        .font(.system(size: 12, weight: strong ? .semibold : .regular))
                        .foregroundStyle(strong ? Palette.accent : section == s ? Palette.body : Palette.secondary)
                        .monospacedDigit()
                }
            }
        } icon: {
            IntentGlyph(icon: symbol).foregroundStyle(tint)
        }
        .tag(s)
    }
}

/// "Deleted …" with Undo.
struct UndoBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let note = model.undo {
            HStack(spacing: 20) {
                Text(note.message).lineLimit(1).truncationMode(.middle).foregroundStyle(.white)
                Button("Undo") { model.undo = nil; note.undo() }
                    .buttonStyle(.plain)
                    .fontWeight(.semibold)
                    .foregroundStyle(Color(light: 0x7FBCFF, dark: 0x7FBCFF))
            }
            .font(.system(size: 13))
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
            .frame(maxWidth: 460)
            .fixedSize(horizontal: true, vertical: true)
            .background(Color(light: 0x2B2B2E, dark: 0x48484A), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            .shadow(color: .black.opacity(0.2), radius: 12, y: 5)
            .transition(.opacity.combined(with: .offset(y: 8)))
        }
    }
}

/// The ways in, pinned under the sidebar so they are never forgotten (Shortcuts.dc.html, option A).
struct ShortcutKey: View {
    private let keys = [("⌥Space", "Capture, any app"), ("⌘K", "Ask or find"), ("⌘T", "Triage")]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(keys, id: \.0) { key, label in
                HStack(spacing: 8) {
                    Text(key)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Palette.body)
                        .padding(.vertical, 2)
                        .frame(width: 58)
                        .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                    Text(label)
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.secondary)
                }
                .frame(height: 24)
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 8)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .top) { Rectangle().fill(Palette.hairline).frame(height: 0.5).padding(.horizontal, 10) }
    }
}

extension AppModel {
    /// Open Items of one Intent, newest first: sorted, and new ones the user put there (a Problem or Idea just captured).
    func open(_ intent: String) -> [Item] {
        items.filter { $0.intent == intent && ($0.status == .sorted || $0.status == .new) }
    }

    func items(for section: Section) -> [Item] {
        switch section {
        case .triage: triage
        case .intent(let i): open(i)
        default: []
        }
    }
}
