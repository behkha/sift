import AppKit
import SiftCore
import SwiftUI

/// Login state of each Claude account, read with `claude auth status` (no tokens).
@MainActor
@Observable
final class AccountsState {
    static let shared = AccountsState()
    var logins: [String: ClaudeAccount.Login] = [:]
    /// Accounts named under "Add account…" whose folder appears once the user signs in.
    var added: [ClaudeAccount] = []
    var installed = Claude.isInstalled(AppModel.shared.settings)
    private var checking = false
    private var pollUntil = Date.distantPast

    var all: [ClaudeAccount] {
        let found = AppModel.shared.claudeAccounts
        return found + added.filter { a in !found.contains { $0.id == a.id } }
    }

    func refresh() {
        let settings = AppModel.shared.settings
        installed = Claude.isInstalled(settings)
        guard installed, !checking else { return }
        checking = true
        let accounts = all
        Task {
            await withTaskGroup(of: (String, ClaudeAccount.Login).self) { group in
                for a in accounts { group.addTask { (a.id, await Self.ask(a, settings)) } }
                for await (id, login) in group { apply(login, to: id) }
            }
            checking = false
        }
    }

    /// `claude` blocks, so it runs off the cooperative pool.
    private nonisolated static func ask(_ a: ClaudeAccount, _ s: SiftSettings) async -> ClaudeAccount.Login {
        await withCheckedContinuation { c in
            DispatchQueue.global(qos: .userInitiated).async { c.resume(returning: a.login(settings: s)) }
        }
    }

    private func apply(_ login: ClaudeAccount.Login, to id: String) {
        let before = logins[id]
        withAnimation(Motion.smooth(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)) { logins[id] = login }
        // Signed in again: carry on with what the old login stopped.
        if id == AppModel.shared.settings.claudeConfigDir ?? "", before != login, case .signedIn = login,
           AppModel.shared.sorterNeedsSettings { AppModel.shared.resumeSorting() }
    }

    /// After a command is copied, watch for the sign-in (or install) for ten minutes.
    func expectChange() {
        let idle = pollUntil < Date()
        pollUntil = Date().addingTimeInterval(600)
        guard idle else { return }
        Task {
            while pollUntil > Date() {
                try? await Task.sleep(for: .seconds(4))
                refresh()
                if installed, !logins.values.contains(.signedOut), added.allSatisfy({ logins[$0.id] != nil }) { break }
            }
            pollUntil = .distantPast
        }
    }
}

/// The Settings page of the main window (open-source-options.html, "In the window").
struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @LocalState private var accounts = AccountsState.shared
    @LocalState private var naming = false
    @LocalState private var newName = ""
    @LocalState private var customJob: String?
    @LocalState private var customModel = ""
    @LocalState private var name = ""
    @LocalState private var about = ""
    @FocusState private var focus: Field?

    private enum Field: Hashable { case name, about, account }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Settings")
                    .font(.system(size: 34, weight: .bold))
                    .tracking(-0.6)
                    .foregroundStyle(Palette.label)
                heading("Claude account")
                group { if accounts.installed { accountRows } else { install } }
                heading("Model and effort")
                group {
                    jobRow("Sorting", "sort")
                    divider
                    jobRow("Briefs", "brief")
                    divider
                    jobRow("Ask Claude (⌘↩)", "write")
                    divider
                    jobRow("Chat", "chat")
                }
                heading("About you")
                group {
                    HStack {
                        Text("Name").fontWeight(.medium)
                        TextField("Name", text: $name, prompt: Text("What Claude calls you"))
                            .textFieldStyle(.plain)
                            .multilineTextAlignment(.trailing)
                            .focused($focus, equals: .name)
                            .onSubmit(saveProfile)
                    }
                    .row()
                    divider
                    TextField("About you", text: $about, prompt: Text("What you work on and what you want from what you save"), axis: .vertical)
                        .textFieldStyle(.plain)
                        .lineSpacing(3)
                        .lineLimit(3...10)
                        .focused($focus, equals: .about)
                        .row()
                }
            }
            .font(.system(size: 13))
            .foregroundStyle(Palette.label)
            .frame(maxWidth: 600, alignment: .leading)
            .padding(.horizontal, 64)
            .padding(.top, 56)
            .padding(.bottom, 40)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .onAppear {
            name = model.settings.name
            about = model.settings.about
            accounts.refresh()
        }
        .onDisappear(perform: saveProfile)
        .onChange(of: focus) { saveProfile() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in saveProfile() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in accounts.refresh() }
        .alert("Model id", isPresented: Binding(get: { customJob != nil }, set: { if !$0 { customJob = nil } })) {
            TextField("claude-sonnet-5-5", text: $customModel)
            Button("Use") {
                let id = customModel.trimmingCharacters(in: .whitespacesAndNewlines)
                if let j = customJob, !id.isEmpty { setJob(j) { $0.model = id } }
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    // MARK: Account

    private var install: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("Install Claude Code").fontWeight(.medium)
            CommandBox(command: ClaudeAccount.installCommand) { accounts.expectChange() }
        }
        .row()
    }

    @ViewBuilder
    private var accountRows: some View {
        ForEach(accounts.all) { a in
            accountRow(a)
            divider
        }
        if naming {
            VStack(alignment: .leading, spacing: 9) {
                TextField("Account name", text: $newName, prompt: Text("Name, e.g. work"))
                    .textFieldStyle(.plain)
                    .focused($focus, equals: .account)
                    .onSubmit(add)
                HStack(spacing: 8) {
                    Button("Cancel") { naming = false; newName = "" }
                    Button("Add", action: add).disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                .buttonStyle(.glass)
            }
            .row()
        } else {
            Button("Add account…") { naming = true; focus = .account }
                .buttonStyle(.plain)
                .foregroundStyle(Palette.accent)
                .fontWeight(.medium)
                .row()
        }
    }

    private func add() {
        guard !newName.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        let a = ClaudeAccount.new(newName)
        if !accounts.all.contains(where: { $0.id == a.id }) {
            accounts.added.append(a)
            accounts.refresh()
        }
        naming = false
        newName = ""
    }

    private func accountRow(_ a: ClaudeAccount) -> some View {
        let login = accounts.logins[a.id]
        let on = a.id == model.settings.claudeConfigDir ?? ""
        var title = a.name
        var plan: String?
        if case .signedIn(let email, let p) = login { title = email ?? a.name; plan = p }
        return VStack(alignment: .leading, spacing: 9) {
            Button { model.useClaudeAccount(a.configDir) } label: {
                HStack(spacing: 10) {
                    Image(systemName: on ? "largecircle.fill.circle" : "circle")
                        .font(.system(size: 15))
                        .foregroundStyle(on ? Palette.accent : Palette.secondary)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(title).fontWeight(.medium)
                        Text(a.path).font(.system(size: 11.5)).foregroundStyle(Palette.secondary)
                    }
                    Spacer()
                    if login == .signedOut {
                        Text("Signed out").font(.system(size: 12, weight: .semibold)).foregroundStyle(Palette.warning)
                    } else if let plan {
                        Text(plan).font(.system(size: 12)).foregroundStyle(Palette.secondary)
                    } else if login == nil {
                        ProgressView().controlSize(.small)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(on ? .isSelected : [])
            if login == .signedOut {
                CommandBox(command: a.loginCommand) { accounts.expectChange() }.padding(.leading, 26)
            }
        }
        .row()
    }

    // MARK: Model and effort

    private func jobRow(_ title: String, _ key: String) -> some View {
        let job = model.settings.job(key)
        return HStack(spacing: 10) {
            Text(title).fontWeight(.medium)
            Spacer()
            Menu {
                ForEach(Job.models + (Job.models.contains(job.model) ? [] : [job.model]), id: \.self) { m in
                    Toggle(Job.title(model: m), isOn: Binding(get: { job.model == m }, set: { _ in setJob(key) { $0.model = m } }))
                }
                Divider()
                Button("Other…") { customModel = job.model; customJob = key }
            } label: { PopLabel(Job.title(model: job.model)) }
            .accessibilityLabel("\(title) model, \(Job.title(model: job.model))")
            Menu {
                ForEach(Job.efforts, id: \.self) { e in
                    Toggle(Job.title(effort: e), isOn: Binding(get: { job.effort == e }, set: { _ in setJob(key) { $0.effort = e } }))
                }
            } label: { PopLabel(Job.title(effort: job.effort)) }
            .accessibilityLabel("\(title) effort, \(Job.title(effort: job.effort))")
        }
        .popMenus()
        .row()
    }

    private func setJob(_ key: String, _ change: (inout Job) -> Void) {
        var s = model.settings
        var j = s.job(key)
        change(&j)
        s.jobs[key] = j
        model.saveSettings(s)
    }

    private func saveProfile() {
        guard name != model.settings.name || about != model.settings.about else { return }
        var s = model.settings
        s.name = name
        s.about = about
        model.saveSettings(s)
    }

    // MARK: Parts

    private var divider: some View { Rectangle().fill(Palette.hairline).frame(height: 0.5).padding(.leading, 14) }

    private func heading(_ t: String) -> some View {
        Text(t)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(Palette.secondary)
            .padding(.top, 26)
            .padding(.bottom, 8)
            .accessibilityAddTraits(.isHeader)
    }

    private func group<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 0, content: content)
            .background(Palette.well, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

private extension View {
    func row() -> some View {
        padding(.horizontal, 14).padding(.vertical, 11).frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
    }
}

/// A Terminal command with a Copy button.
struct CommandBox: View {
    let command: String
    var onCopy: () -> Void = {}
    @LocalState private var copied = false

    var body: some View {
        HStack(spacing: 8) {
            Text(command)
                .font(.system(size: 11.5, design: .monospaced))
                .foregroundStyle(Palette.body)
                .textSelection(.enabled)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Palette.content, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Palette.hairline, lineWidth: 0.5))
            Button {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(command, forType: .string)
                copied = true
                onCopy()
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) { copied = false }
            } label: {
                Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "square.on.square")
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 70)
            }
            .buttonStyle(.glass)
        }
    }
}

/// The label of a pop-up control.
struct PopLabel: View {
    let text: String
    var tinted = false
    init(_ text: String, tinted: Bool = false) { self.text = text; self.tinted = tinted }

    var body: some View {
        HStack(spacing: 5) {
            Text(text).fontWeight(.medium).lineLimit(1)
            Image(systemName: "chevron.down").font(.system(size: 8, weight: .semibold)).opacity(0.7)
        }
        .font(.system(size: 13))
        .foregroundStyle(tinted ? Palette.brief : Palette.label)
        .padding(.horizontal, 9)
        .frame(height: 26)
        .background(tinted ? Palette.brief.opacity(0.1) : Palette.card, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay { if !tinted { RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Palette.hairline, lineWidth: 0.5) } }
        .contentShape(Rectangle())
    }
}

extension View {
    /// Menus that show only their `PopLabel`.
    func popMenus() -> some View { menuStyle(.button).menuIndicator(.hidden).buttonStyle(.plain) }
}
