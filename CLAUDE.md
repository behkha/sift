# Sift

Native macOS app (SwiftUI, Liquid Glass) + Claude Code plugin. Read `STATE.md` first, use the terms in
`GLOSSARY.md` exactly, decisions in `docs/adr/`, approved design in `docs/design/` (do not redesign): `docs/design/retest/CONTRACT.md`
first, then `docs/design/purpose/CONTRACT.md` for what it does not mention. Product facts: `PRODUCT.md`. Look: global `personal-ui` skill.

- Build: `swift build`; app bundle: `scripts/package.sh [debug|release] [--install|--dev]`. Command Line Tools only, no Xcode.
  `--dev` makes `dist/Sift Dev.app`, which runs beside an installed Sift; never open a new build on `~/Sift` (it migrates it).
  Opening it takes the user's focus: ask first, start it with `SIFT_QUIET=1` (verify skill).
- `@State` is a macro whose plugin ships only with Xcode: use `@LocalState` (alias in `Theme.swift`).
- `Settings` collides with SwiftUI's scene; the settings type is `SiftSettings`.
- Library: `~/Sift` or `$SIFT_LIBRARY`. Files are the truth; `AppModel` mirrors them via FSEvents.
- Briefs: one Recipe file each in `~/Sift/recipes/` (ADR 0005). Never put who the user is in a prompt: use
  `SiftSettings.who` and `about`.
- Icon: `swift scripts/make-icon.swift` writes `Packaging/AppIcon.icns`; the menu bar mark is `Grain.swift`.
- AI: `Claude.run` → plain `claude -p` (never `--bare`; safe mode, so no personal CLAUDE.md leaks in), model/effort per job in `~/Sift/settings.json`.
  Chat (`ChatProcess`, ADR 0007) cannot use safe mode: `--setting-sources ""` and `--strict-mcp-config` isolate it instead.
- A thing is Untried, Works, Ruled out (a no: tries, reason, date) or Never (ADR 0008). Old status words stay in the files; read
  `item.state`, end a try with `AppModel.give` or `record_verdict`, never by setting `status`.
- Intents are files in `~/Sift/intents/` (ADR 0006); an Item's `intent` is an id, never a fixed list.
- No unit tests. Verify by running: `.claude/skills/verify/SKILL.md`.
- Glass only on sidebar, toolbar and floating panels; content solid. Springs `.smooth`, `.snappy` for Triage;
  respect Reduce Motion and Reduce Transparency.
