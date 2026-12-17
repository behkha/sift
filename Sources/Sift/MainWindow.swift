import AppKit
import SiftCore
import SwiftUI

/// What the sidebar can show.
enum Section: Hashable {
    case today, triage, intent(Intent), problems, ideas, brief(String), settings

    init?(name: String) {
        switch name {
        case "today": self = .today
        case "triage": self = .triage
        case "problems": self = .problems
        case "ideas": self = .ideas
        case "settings": self = .settings
        default:
            if let i = Intent(loose: name) { self = .intent(i) }
            else { return nil }
        }
    }

    /// Empty for a Brief, whose name is its Recipe's.
    var title: String {
        switch self {
        case .today: "Today"
        case .triage: "Triage"
        case .intent(let i): i.title
        case .problems: "Problems"
        case .ideas: "Ideas"
        case .brief: ""
        case .settings: "Settings"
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
            Sidebar(section: $model.section)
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
                case .brief(let kind):
                    BriefView(kind: kind).id(kind)
                case .settings:
                    SettingsView()
                case let s:
                    SortedView(section: s, selected: Binding(
                        get: { model.selection[s] }, set: { model.selection[s] = $0 }))
                }
            }
            .background(Palette.content)
            .ignoresSafeArea(.container, edges: .top)
            .overlay(alignment: .bottom) { UndoBar().padding(.bottom, 22) }
        }
        .navigationSplitViewStyle(.balanced)
        .toolbar(removing: .title)
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        .frame(minWidth: 1000, minHeight: 620)
        .sheet(item: $model.editing) { RecipeEditor(draft: $0).environment(model) }
        .preferredColorScheme(model.settings.appearance.colorScheme)
        .background {
            // ⌘T opens Triage, ⌘N opens Capture, from anywhere in the window.
            Button("") { model.section = .triage }.keyboardShortcut("t", modifiers: .command).hidden()
            Button("") { CaptureController.shared.show() }.keyboardShortcut("n", modifiers: .command).hidden()
        }
    }
}

struct Sidebar: View {
    @Environment(AppModel.self) private var model
    @Binding var section: Section?

    var body: some View {
        List(selection: $section) {
            row(.today, symbol: "calendar", tint: Palette.problem)
            row(.triage, symbol: "tray", tint: Palette.accent, count: model.triage.count, strong: true)
            SwiftUI.Section("Intents") {
                ForEach(Intent.allCases) { i in
                    row(.intent(i), symbol: i.symbol, tint: Palette.tint(i), count: model.open(i).count)
                }
            }
            SwiftUI.Section("Yours") {
                row(.problems, symbol: "exclamationmark.circle", tint: Palette.problem, count: model.own(.problem).count)
                row(.ideas, symbol: "lightbulb", tint: Palette.idea, count: model.own(.idea).count)
            }
            SwiftUI.Section {
                // A row, not a section header: a header is one button that folds the list, + included.
                HStack {
                    Text("Briefs").font(.system(size: 11, weight: .semibold)).foregroundStyle(Palette.secondary).accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button { model.newRecipe() } label: { Image(systemName: "plus").frame(width: 22, height: 18).contentShape(Rectangle()) }
                        .buttonStyle(.plain)
                        .help("New Brief")
                        .accessibilityLabel("New Brief")
                }
                .selectionDisabled()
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
        .safeAreaInset(edge: .bottom, spacing: 0) { VStack(spacing: 0) { settingsRow; ShortcutKey() } }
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

    private func row(_ s: Section, title: String? = nil, symbol: String, tint: Color, count: Int? = nil, strong: Bool = false) -> some View {
        Label {
            HStack {
                Text(title ?? s.title).lineLimit(1)
                Spacer()
                if let count, count > 0 {
                    Text("\(count)")
                        .font(.system(size: 12, weight: strong ? .semibold : .regular))
                        .foregroundStyle(strong ? Palette.accent : Palette.secondary)
                        .monospacedDigit()
                }
            }
        } icon: {
            Image(systemName: symbol).foregroundStyle(tint)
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
    private let keys = [("⌥Space", "Capture, any app"), ("⌘N", "Capture"), ("⌘T", "Triage")]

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
    /// Open Items of one Intent (sorted, not in Triage), newest first.
    func open(_ intent: Intent) -> [Item] {
        items.filter { $0.status == .sorted && $0.intent == intent }
    }

    /// Open Problems or Ideas.
    func own(_ kind: Kind) -> [Item] {
        items.filter { $0.kind == kind && ($0.status == .sorted || $0.status == .new || $0.status == .triage) }
    }

    func items(for section: Section) -> [Item] {
        switch section {
        case .triage: triage
        case .intent(let i): open(i)
        case .problems: own(.problem)
        case .ideas: own(.idea)
        default: []
        }
    }
}
