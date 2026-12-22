import AppKit
import SiftCore
import SwiftUI

/// Folders and repos to offer: used before, then where Claude Code runs, then the user's GitHub repos.
@MainActor
@Observable
final class ProjectChoices {
    static let shared = ProjectChoices()
    private var folders: [Project] = []
    private var repos: [Project] = []
    private var loadedAt = Date.distantPast

    func load() {
        guard Date().timeIntervalSince(loadedAt) > 300 else { return }
        loadedAt = Date()
        DispatchQueue.global(qos: .userInitiated).async {
            let library = Project.folder(Library.shared.root.path)
            let f = Project.claudeFolders().filter { $0 != library }
            DispatchQueue.main.async { MainActor.assumeIsolated { Self.shared.folders = f } }
            let r = Project.githubRepos()
            DispatchQueue.main.async { MainActor.assumeIsolated { Self.shared.repos = r } }
        }
    }

    func matches(_ query: String) -> [Project] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        var out: [Project] = []
        // A typed or pasted path or link comes first.
        if let typed = Project(q) {
            switch typed {
            case .folder(let p):
                var dir: ObjCBool = false
                if FileManager.default.fileExists(atPath: p, isDirectory: &dir), dir.boolValue { out.append(typed) }
            case .github: out.append(typed)
            }
        }
        for p in AppModel.shared.items.compactMap(\.project) + folders + repos
        where !out.contains(p) && (q.isEmpty || p.id.localizedCaseInsensitiveContains(q)) {
            out.append(p)
            if out.count >= 6 { break }
        }
        return out
    }

    static func chooseFolder() -> Project? {
        let p = NSOpenPanel()
        p.canChooseFiles = false
        p.canChooseDirectories = true
        p.canCreateDirectories = true
        p.prompt = "Choose"
        NSApp.activate()
        return p.runModal() == .OK ? p.url.map { .folder($0.path) } : nil
    }
}

extension Project {
    var symbol: String {
        switch self {
        case .folder: "folder"
        case .github: "arrow.triangle.branch"
        }
    }
}

/// The rows under the filter field; the last one opens the folder panel.
struct ProjectRows: View {
    let matches: [Project]
    let index: Int
    var onPick: (Project) -> Void
    var onChoose: () -> Void

    var body: some View {
        VStack(spacing: 2) {
            ForEach(Array(matches.enumerated()), id: \.element.id) { n, p in
                row(p.symbol, p.name, p.place, on: n == index) { onPick(p) }
            }
            row("folder.badge.plus", "Choose folder…", "", on: index == matches.count, action: onChoose)
        }
    }

    private func row(_ symbol: String, _ name: String, _ place: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: symbol).font(.system(size: 14)).frame(width: 18).foregroundStyle(on ? Palette.onCommit : Palette.ink3)
                Text(name).fontWeight(.medium).lineLimit(1).truncationMode(.middle).layoutPriority(1)
                Spacer(minLength: 12)
                // Long paths shorten from the start, inside the popover, never past its edge.
                Text(place).font(.system(size: 13)).opacity(on ? 0.85 : 0.65).lineLimit(1).truncationMode(.head)
                    .frame(maxWidth: 170, alignment: .trailing)
            }
            .font(.system(size: 15))
            .foregroundStyle(on ? Palette.onCommit : Palette.ink)
            .padding(.horizontal, 12)
            .frame(height: 36)
            .background(on ? Palette.commit : .clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// The picker as a popover, for an Item already saved.
struct ProjectPopover: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let item: Item
    @LocalState private var query = ""
    @LocalState private var index = 0
    @FocusState private var focused: Bool

    var body: some View {
        let matches = ProjectChoices.shared.matches(query)
        VStack(alignment: .leading, spacing: 8) {
            TextField("Folder, repo or link", text: $query)
                .textFieldStyle(.plain)
                .font(.system(size: 15))
                .padding(.horizontal, 10)
                .focused($focused)
                .onSubmit { if index < matches.count { pick(matches[index]) } else { choose() } }
                .onKeyPress(.downArrow) { index = min(index + 1, matches.count); return .handled }
                .onKeyPress(.upArrow) { index = max(index - 1, 0); return .handled }
            ProjectRows(matches: matches, index: min(index, matches.count), onPick: pick, onChoose: choose)
        }
        .padding(12)
        .frame(width: 380)
        .presentationBackground(Palette.ground)
        .onChange(of: query) { index = 0 }
        .onAppear { ProjectChoices.shared.load(); focused = true }
    }

    private func pick(_ p: Project) { model.setProject(item, to: p); dismiss() }

    private func choose() {
        let item = item
        dismiss()
        DispatchQueue.main.async { if let p = ProjectChoices.chooseFolder() { AppModel.shared.setProject(item, to: p) } }
    }
}
