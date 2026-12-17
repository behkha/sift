import AppKit
import SiftCore
import SwiftUI

/// The solid reading pane for one Item, with a floating glass toolbar.
struct ItemDetail: View {
    @Environment(AppModel.self) private var model
    let item: Item
    @LocalState private var confirmInstall = false
    @LocalState private var pickingProject = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(label)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(item.intent.map(Palette.text) ?? Palette.secondary)
                    Text(item.title)
                        .font(.system(size: 30, weight: .bold))
                        .tracking(-0.5)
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
                } else if item.status == .new {
                    Text("Sorting in a minute.")
                        .font(.serif(17))
                        .foregroundStyle(Palette.secondary)
                }
                if item.status == .triage {
                    VStack(alignment: .leading, spacing: 10) {
                        if let u = item.unsure { Text(u).font(.system(size: 13)).foregroundStyle(Palette.secondary) }
                        IntentRow(item: item) { model.accept(item, as: $0) }
                    }
                }
                nextStep
                if let guardNote = item.scopeGuard, item.intent == .build {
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
            .frame(maxWidth: 560, alignment: .leading)
            .padding(.horizontal, 56)
            .padding(.top, 64)
            .padding(.bottom, 40)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .overlay(alignment: .topTrailing) { toolbar.padding(.trailing, 16).padding(.top, 12) }
        .onAppear { if item.status == .sorted, Date().timeIntervalSince(item.touched ?? .distantPast) > 3600 { model.touch(item) } }
        .alert("Run this command?", isPresented: $confirmInstall) {
            Button("Run in Terminal") { runInTerminal(item.command ?? "") }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(item.command ?? "")
        }
    }

    // MARK: Parts

    private var label: String {
        [item.kind.title, item.intent?.title].compactMap { $0 }.joined(separator: " · ")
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

    @ViewBuilder
    private var actions: some View {
        HStack(spacing: 8) {
            if item.intent == .try, item.command != nil {
                Button("Install…") { confirmInstall = true }.buttonStyle(.glassProminent)
            } else if item.url != nil {
                Button("Open") { openSource() }.buttonStyle(.glassProminent)
            }
            if item.intent == .build, item.status == .sorted {
                BriefButton(kind: Brief.project, item: item).buttonStyle(.glass)
            }
            if let done = doneLabel, item.status == .sorted {
                Button(done) { model.markDone(item) }.buttonStyle(.glass)
            }
        }
        .controlSize(.large)
    }

    private var doneLabel: String? {
        switch item.intent {
        case .read: "Mark read"
        case .try: "Mark tried"
        case .build: item.kind.isOwn ? "Mark done" : "Mark built"
        default: nil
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

    private var toolbar: some View {
        GlassEffectContainer {
            HStack(spacing: 2) {
                if item.status == .sorted {
                    toolButton("checkmark", "Mark done") { model.markDone(item) }
                }
                Menu {
                    ForEach(Intent.allCases) { i in
                        Button(i.title) { model.accept(item, as: i) }.disabled(i == item.intent && item.status == .sorted)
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
                if item.url != nil {
                    toolButton("arrow.up.right.square", "Open source") { openSource() }
                }
                toolButton("folder", "Project") { pickingProject = true }
                    .popover(isPresented: $pickingProject, arrowEdge: .bottom) { ProjectPopover(item: item).environment(model) }
                toolButton("trash", "Delete") { model.delete(item) }
            }
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(Palette.body)
            .padding(2)
            .glassEffect(.regular.interactive(), in: Capsule())
        }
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
