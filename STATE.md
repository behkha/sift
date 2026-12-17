# STATE — Personal AI inbox (X posts, articles, repos, own ideas)

Goal: build Sift, a native Mac app (ADR 0003). Interview done. Terms: GLOSSARY.md. Decisions: docs/adr/.
## Approved
- Pains: triage, retrieval, follow-through. Anti-goal: a vault/graph to visit. Sources: X (main), articles, GitHub repos, own Problems/Ideas. No Telegram. No bulk import.
- 10-30 Items/day. Mac only: no iPhone, no iCloud, no Xcode.
- Item has Kind + Intent (read/try/build/know/reference); Done per Intent.
- know expires at 30d; untouched read/build asked "keep or drop" at 60d (git keeps all).
- AI sorts all; Triage only for unsure Items, daily. Duplicate news merged into Stories.
- Briefs: project brief, plus one per Recipe the user owns (ADR 0005); in briefs/.
- Comes back via Claude Code (<=5 matching Items, once/day/repo), Triage, menu bar.
  Try-install of skills/prompts always asks first.
- Claude Code access mandatory. Store = plain markdown files (ADR 0002).
- Zero running cost; only the Claude Code subscription (ADR 0001). Personal first; CC side = plugin; open-source later.
- AI = plain `claude -p`; model+effort per job (sorting Sonnet 5.5 med, Briefs Opus 5.5 med).
- R4: Problem Kind, Small Bet Brief, Scope Guard: yes. Full app now (not v0), Apple
  HIG + Liquid Glass, minimal, Apple-grade motion. Design approval before UI code.
- Core belief: great ideas combine things and start from small everyday problems.

## Facts (research: docs/research/)
- api.fxtwitter.com: post text free, no login (2026-12-15); threads, X Articles not verified. Mac: macOS 27.0.1, CLT only (Swift 6.4, SDK 27), no Xcode; builds are ad-hoc signed.

## App (R5)
- Sift; library ~/Sift; code ~/Programming/sift. Surfaces: Share ext, menu bar Triage,
  ⌥Space capture panel, main window. `claude -p` sorts ~1 min after share, batched. Stages 1-6 in order.

## Built before (2026-12-15/16, approved and verified by running)
- Stages 1-6, Share ext, Triage, MCP + skills (ADR 0004), ⌘↩ Ask Claude, account switching.

## Open-source round (2026-12-17, branch open-source-ready)
- Approved, all as recommended in docs/design/open-source-options.html: Settings in the window; Brief sentence +
  New/Edit sheet; sidebar order fills Today; source chips; Delete with Undo; Project button (⌘P); Grain logo.
- Built: all seven. Profile (`name`, `about`) replaces the fixed description of the user in every prompt.
- Starters renamed: What’s new this week, Weekend projects, What to try next (ids weekly, small-bets, try-queue kept).
- Account login state = `claude auth status` (no tokens); sign-in command = `claude auth login`.
- Verified by running on a test library and, for sorting and Briefs, with real Claude on a copy of ~/Sift.
  Tried by hand by the author, all work: model/effort menus, ⌫ in a list, dragging, Choose folder….
- AI jobs run in Claude Code's safe mode (CLAUDE_CODE_SAFE_MODE=1): no CLAUDE.md or plugins in saved fields.
- Publishing: MIT; bundle id stays com.behkha.*; friends build from source (no Developer ID). Public repo: github.com/behkha/sift,
  branch main, starts from one commit; the older history stays local.

## Edit after Triage (2026-12-17)
- Approved (docs/design/edit-options.html): Edit mode (pencil, ⌘E; Done ⌘↩ saves only changed fields, Esc cancels);
  your words only: title, why, next step, command, tags, own note (Problem/Idea body, shown under the summary). Not on new Items.
- Built and verified by running (test library): Edit mode, save on leaving the Item, MCP `edit_item`; renaming a one-line
  Problem/Idea moves its words into the note. Installed.
