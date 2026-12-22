import Foundation

extension Library {
    /// Once, for a library made before Intents were files (ADR 0006): writes the starter Intents with the library's own
    /// expiry and keep-or-drop days, gives each open Problem and Idea whose Intent was only the Sorter's guess its own
    /// list, drops the two settings the Intents now carry, and updates the README Sift wrote. One git commit before and
    /// one after, so the whole step can be reverted. `intents/` is written last: a crash part-way runs it again.
    func migrateToIntentFiles() {
        // Named, even when nothing changed, so `git revert` of the next commit is easy to find.
        commitNowAs("Before Intents as files", allowEmpty: true)
        let raw = rawSettings()
        let starters = Intent.starters(knowDays: raw["knowExpiryDays"] as? Int ?? 30, keepDays: raw["keepOrDropDays"] as? Int ?? 60)

        for var item in loadAll() where item.kind.isOwn && item.isOpen {
            // The user's own choice (confidence 1) stays; a guess, or no Intent yet, moves to Problems or Ideas.
            // A missing confidence counts as a guess: only the Sorter and old test files leave it out.
            guard (item.confidence ?? 0) < 1 else { continue }
            let home = item.kind == .problem ? "problems" : "ideas"
            if item.intent != home, let was = item.intent { item.alt = was }
            item.intent = home
            item.confidence = 1
            if item.status == .triage, item.unsure?.hasPrefix("Sift thinks") ?? true {
                // It waited only because the Sorter was unsure of the Intent; it has one now.
                item.status = .untried
                item.unsure = nil
            }
            save(item, message: "Move \(item.id) → \(home)")
        }


        let readme = root.appending(path: "README.md")
        if let text = try? String(contentsOf: readme, encoding: .utf8),
           text.contains("`intent`: read, try, build, know, reference (empty until sorted)") {
            queueWrite(Self.readme, to: readme)
        }

        writeStarters(starters)
        // Only now, with the days safe in the Intents: `SiftSettings` no longer has knowExpiryDays and keepOrDropDays.
        if !raw.isEmpty { saveSettings(loadSettings()) }
        commitNowAs("Intents as files")
    }

    /// Writes the starters into a scratch folder and moves it into place in one step: `intents/` never exists half-made.
    func writeStarters(_ starters: [Intent]) {
        let fm = FileManager.default
        let tmp = root.appending(path: ".intents-new", directoryHint: .isDirectory)
        try? fm.removeItem(at: tmp)
        try? fm.createDirectory(at: tmp, withIntermediateDirectories: true)
        for i in starters { try? i.markdown().write(to: tmp.appending(path: "\(i.id).md"), atomically: true, encoding: .utf8) }
        try? fm.moveItem(at: tmp, to: intentsDir)
        commit("Starter Intents")
    }
}
