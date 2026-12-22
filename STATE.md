# STATE — Sift, personal AI inbox (native Mac app + Claude Code plugin)

Terms: GLOSSARY.md. Decisions: docs/adr/. Research: docs/research/. Library ~/Sift, code ~/Programming/sift.
## Standing decisions
- Pains: triage, retrieval, follow-through. Anti-goal: a vault to visit. Mac only, no iCloud, no Xcode (Command Line Tools, ad-hoc signed).
- Zero running cost: only the Claude Code subscription. Store = markdown files in git. AI = `claude -p`, model and effort per job.
- AI sorts all; Triage only for unsure Items. Briefs = Recipes the user owns. Running a command always asks first.
- Claude Code side: MCP server in the app, skills, once-a-day match hook. Design approval before UI code. No unit tests; verify by running.
- Open source: MIT, github.com/behkha/sift, only local branch `public` is pushed, one squashed commit at a time, ask first. Never push master,
  open-source-ready, purpose or retest. Publish without docs/design/purpose/*.html and docs/design/retest/options.html (the user's saved Items); reword counts and
  names of saved Items in STATE, PRODUCT, ADR 0008 and both contracts.
## Retest round (from 2026-12-22, branch `retest`, from purpose)
- User asked: make "trust your bad experiences less, re-test what you ruled out" (the hot stove effect) the foundation of Sift, restructure the
  whole app on it, and use the global personal-ui skill for the look.
- Finding: what was not worth it got deleted. No try, reason or date of a no was ever recorded.
- Idea: Saved → first try → Works or Ruled out. A no keeps its reason, date and tries, cools with age, is changed by what the user saves, and one a
  month comes back. Never = serious downside, not offered again. Wait after a no: 3 months untried, 6 after one try, 1 year, 2 years; at once on change.
- **Approved 2026-12-22**: Then and now · One list · Both (saved and from life) · On its own · all round 2 screens.
  Build reference: `docs/design/retest/CONTRACT.md` (stages 1 to 7, done criteria at its end). Words: GLOSSARY.
- Lead's own calls, to tell the user at the end: old status words stay in the files; "Later" on the first day; "I have any time" and the weekly
  Brief under Today go, as in the approved mockups (Briefs stay in the sidebar); shortcut hints lose ⌘T, the key stays.
- **Done**: stages 1 to 6 in code (stages 3 to 6 landed as one commit), run in Sift Dev on seeded libraries and a copy of ~/Sift with real Claude.
  README, verify skill, CLAUDE.md. Two reviews (24 and 12 findings, all fixed but two rare ones in ISSUES.md) and the mockup comparison (8 gaps closed) done.
  **Installed 2026-12-23** as 2.0.0 (app, Share extension, plugin, server) on the real library: no text changed, tries written for what worked.
- 2026-12-23, with the user's yes: the quiet run (SIFT_QUIET, their window stayed in front). Passed: ↑ ↓ ⌫ after Back, ↩ and leaving in every words
  field, "When?" with a slip and a date, a reason typed just before Never, Undo after an edit and after Delete, Still no without words, Later, the menu
  bar panel's "Why not?" kept on closing, nine views light or dark within 1 to 5 points of the mockups. Found and fixed: after ↩ in a words field or Save
  the page had no keyboard. Not verified: Reduce Motion, Reduce Transparency, VoiceOver spoken.
- No app launches while the user works: ask before each run.
- At install: every open Claude Code session must be restarted, an old running sift-mcp would drop `tries` when it saves an Item.
- Keep: capture, sorting, Triage, chat, Briefs, MCP, files in git. Pinterest not searched (Chrome not connected to that session).
## Purpose round (done 2026-12-17, branch `purpose`, installed and published as aa2dc7b)
- Own Intents, Three for today, chat on the page, Intent maker, coloured tiles. Contract: `docs/design/purpose/CONTRACT.md`.
- One Done everywhere, then "What came of it?"; at most three open picks, started first; Undo takes back only what Claude's one call changed.
- Build and test only with `dist/Sift Dev.app` on seeded libraries or copies (verify skill); a new build migrates the library it opens.
- Not verified: dragging Intents, Reduce Motion and Reduce Transparency toggled, VoiceOver spoken, a third "Not today", usage limit with real
  Claude, Return in Triage, the "I have" menu by hand. Known and filed: ISSUES.md.
