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
        PageScroll(foot: 40) {
            Group {
                PageTitle(text: "Settings").frame(height: 40)
                SectionTitle("Claude account")
                group { if accounts.installed { accountRows } else { install } }
                SectionTitle("Model and effort")
                group {
                    jobRow("Sorting", "sort")
                    divider
                    jobRow("Briefs", "brief")
                    divider
                    jobRow("Ask Claude (⌘↩)", "write")
                    divider
                    jobRow("Chat", "chat")
                }
                SectionTitle("About you")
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
            .font(.system(size: 15))
            .foregroundStyle(Palette.ink)
            .frame(maxWidth: 680, alignment: .leading)
        }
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
                    Pill("Add", .commit, small: true, action: add).disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
                    Pill("Cancel", .plain, small: true) { naming = false; newName = "" }
                }
            }
            .row()
        } else {
            Button("Add account…") { naming = true; focus = .account }
                .buttonStyle(.plain)
                .foregroundStyle(Palette.ink)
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
                        .foregroundStyle(on ? Palette.ink : Palette.ink3)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(title).fontWeight(.medium)
                        Text(a.path).font(.system(size: 13)).foregroundStyle(Palette.ink3)
                    }
                    Spacer()
                    if login == .signedOut {
                        Text("Signed out").font(.system(size: 14, weight: .medium)).foregroundStyle(Palette.ink)
                    } else if let plan {
                        Text(plan).font(.system(size: 14)).foregroundStyle(Palette.ink3)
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

    private var divider: some View { Hairline() }

    private func group<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 0, content: content)
            .padding(.horizontal, 24)
            .padding(.vertical, 8)
            .background(Palette.block, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

private extension View {
    func row() -> some View {
        padding(.vertical, 12).frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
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
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(Palette.ink2)
                .textSelection(.enabled)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Palette.inset, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            Pill(copied ? "Copied" : "Copy", .inset, small: true) {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(command, forType: .string)
                copied = true
                onCopy()
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) { copied = false }
            }
        }
    }
}

/// The label of a pop-up control.
struct PopLabel: View {
    let text: String
    /// On the ground (a Brief's sentence) instead of in a block.
    var onGround = false
    init(_ text: String, onGround: Bool = false) { self.text = text; self.onGround = onGround }

    var body: some View {
        HStack(spacing: 6) {
            Text(text).fontWeight(.medium).lineLimit(1)
            Image(systemName: "chevron.down").font(.system(size: 10, weight: .medium)).foregroundStyle(Palette.ink3)
        }
        .font(.system(size: 14))
        .foregroundStyle(Palette.ink)
        .padding(.horizontal, 14)
        .frame(height: 32)
        .background(onGround ? Palette.block : Palette.inset, in: Capsule())
        .contentShape(Capsule())
    }
}

extension View {
    /// Menus that show only their `PopLabel`.
    func popMenus() -> some View { menuStyle(.button).menuIndicator(.hidden).buttonStyle(.plain) }
}
