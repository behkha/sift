---
name: verify
description: Build, run and drive the Sift Mac app on a seeded test library, screenshot each surface and compare it with the approved mockups in docs/design. Use after any change to Sources/ or before reporting a stage done.
---

# Verify Sift

Never run a new build on `~/Sift`: the first launch migrates a library. The user's own Sift may be running; never
`pkill -x Sift`, stop only the pid you started.

1. Build the dev app, which runs beside an installed Sift: `scripts/package.sh debug --dev` → `dist/Sift Dev.app`
   (bundle id `com.behkha.sift.dev`, process "Sift Dev": no `sift://` scheme, no Share extension, no Services, no ⌥Space,
   its own defaults and window frame). `scripts/package.sh debug --install` is only for the final install.
2. Seed a test library, never `~/Sift`:
   `python3 scripts/seed-testlib.py $SCRATCH/lib [light|dark] [--intents 5|7|11] [--many] [--old]`
   (`--old`: a library from before Intents were files, to check the migration; for the real thing, `cp -R ~/Sift` to the
   scratchpad first.) `--noes 0|1|10|60`: how many noes (0 is the first day); `--answered`: the month already has its verdict.
   The user works on this Mac: ask before you open the app, do everything in one short run, and start it quietly:
   `open -g -n --env SIFT_LIBRARY=$SCRATCH/lib --env SIFT_QUIET=1 "dist/Sift Dev.app"`. Without SIFT_QUIET every URL below
   brings it to the front. The menu bar panel, Capture and toasts float above everything either way. `pgrep -f "Sift Dev"` gives its pid.
3. Drive it with the same URLs a user takes: `swift scripts/drive.swift "<url>"` posts them to the dev app only.
   - `sift://open?section=month|untried|works|out|triage|settings|<intent id>|<recipe id>`, `sift://open?item=<id>`
   - `sift://capture?kind=Problem|Idea|Link|No`, `sift://add?url=<encoded>&text=<encoded>`, `sift://triage` (menu bar panel)
   - Dev only: `sift://debug?size=1200x760` (window size), `appearance=light|dark|system`,
     `maker=new|close|<intent id>` (the Intent maker), `chat=<item id>&say=<text>` (an Item's chat), `ask=<text>` (library
     chat from This month), `start=<item id>` (Start; `&here=1` keeps the list behind it), `stop=1` (stop every chat), `claudecode=<item id>` (Open in Claude Code), `retry=<item id>` (Try again), `maker=new&name=…&about=…&start=…`,
     `screen=0` (move the window to that screen; 0 is the Retina one, for 2x README shots),
     `key=k` (⌘K), `verdict=<item id>&say=works|no|never|skip`, `words=<text>` (what happened, or "Why not?"), `undo=1`,
     `no=<text>` (write down a no), `another=1`, `nextmonth=1`, `firstday=pick|later`, `recipe=new|<id>`.
   - Real keys and clicks, sent to the dev window only: `press=down|up|return|delete|escape|tab|space|<text>`,
     `click=x,y` (points from its top left); add `panel=1` for the menu bar panel or Capture. Never `press=space` in Triage,
     nor text with spaces unless a field has focus: Space opens the thing's link in the user's browser.
   - `ax=1` writes what VoiceOver finds in the window, `who=1` what has focus, to `driver.txt` in the test library.
   - The stub chat reacts to words: "done", "find", "persian", "slow", "die" (once), "signed out".
   - Never `open "sift://…"` and never the `mcp__plugin_sift_sift__*` tools while testing: both reach the user's Sift and `~/Sift`.
4. Screenshot by window: `swift scripts/windows.swift "Sift Dev"` lists `id layer x y w h`; then
   `screencapture -x -o -l <id> .verify/<name>.png`. The mockups are 1200×760: size the window to match first.
5. Render a mockup: `scripts/render-mockup.sh Main` (any `docs/design/**/<name>.dc.html`) → `.verify/mockup-*.png`.
   The mockups of the purpose and retest rounds are not in this repository; compare with `docs/images/`.
6. Compare in a subagent that returns text only (image analysis never in the lead's context). Known, approved
   differences: system glass sidebar and traffic lights, SF Symbols for the mockups' line icons, locale date order,
   colour-profile shift of #0A84FF in captures.
7. Clicks and keys: the computer-use `app_*` tools on app `com.behkha.sift.dev` (no Dock icon needed). If its window is on
   another Space, `app_bring_to_current_space` first. Type with `app_ax_find` → `element_index` → `app_type`. Right clicks
   (context menus) are refused in the background. Image analysis runs in a subagent that returns text.
8. The test library brings a stub `claude` (`claudePath`): default account signed in, others signed out; it answers
   sorting, next steps, noes and what changed them, Briefs and ⌘↩ by schema, and chat (stream-json) from `claude-stub-chat.py`, with
   no tokens. The last prompt and arguments land in `last-prompt.txt` and `last-args.txt` there. For real Claude, copy
   `~/Sift` and use it sparingly; a signed-out account shows its note in Triage and in chat.
