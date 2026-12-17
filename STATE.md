# STATE — Sift, personal AI inbox (native Mac app + Claude Code plugin)

Terms: GLOSSARY.md. Decisions: docs/adr/. Research: docs/research/. Library ~/Sift, code ~/Programming/sift.
## Standing decisions
- Pains: triage, retrieval, follow-through. Anti-goal: a vault to visit. Mac only, no iCloud, no Xcode (Command Line Tools, ad-hoc signed).
- Zero running cost: only the Claude Code subscription. Store = markdown files in git. AI = `claude -p`, model and effort per job.
- AI sorts all; Triage only for unsure Items. Briefs = Recipes the user owns. Running a command always asks first.
- Claude Code side: MCP server in the app, skills, once-a-day match hook. Design approval before UI code. No unit tests; verify by running.
- Open source: MIT, github.com/behkha/sift, only local branch `public` is pushed, one squashed commit at a time, ask first. Never push master,
  open-source-ready or purpose.
## Built and verified before (2026-12-15 to 17)
- Capture (Share, ⌥Space, ⌘↩ Ask Claude), sorting, Triage, Briefs, Settings with accounts, sources, Delete with Undo, Project, Edit mode, MCP, plugin.

## Purpose round (2026-12-17, branch `purpose`, from open-source-ready)
- User asked: own Intents with icon and colour; Intents and Yours merged; built-in chat; a reason to open Sift daily. Finding: things were saved and opened, none finished.
- **Approved, all as recommended**: Three for today · Chat on the page · Paint it (Intent maker) · Coloured tiles. This replaces the older window mockups
  where they differ. Contract, the only build reference: `docs/design/purpose/CONTRACT.md`.
- **Done (2026-12-17)**: all six stages, two lead review rounds, a last fresh-eyes review, and five hands-on test runs (three with real Claude on copies of ~/Sift). Build and test only with
  `dist/Sift Dev.app` on seeded libraries or copies (verify skill); a new build migrates the library it opens.
- What the reviews settled (details in the contract): one Done everywhere, at once, then "What came of it?"; Done and Dropped states with Reopen;
  at most three open picks, started ones first; Undo takes back only what Claude's one call changed; a finished Item stays on Done when its
  Intent is deleted (finishing sets `started`); mid-steps "done" means the step, after the last one Claude calls `mark_done`.
- Verified by running: upgrade of an older library (no text changed), Today, Start, Done, outcome, Reopen, Not today, maker, emoji,
  Undo after a hand edit, library chat, ⌘K, ↓ ↩, project briefs, Open in Claude Code (right folder, prompt and conversation), Triage by key,
  menu bar picks, light and dark, 1000 wide.
- Not verified: dragging Intents, Reduce Motion and Reduce Transparency toggled, VoiceOver spoken, a third "Not today", usage limit with real
  Claude, Return in Triage, the "I have" menu by hand, VoiceOver's reading of Today's field.
- Known and filed: ISSUES.md. Next: daily use; nothing else is approved or planned. Publishing to GitHub needs the user's yes.
