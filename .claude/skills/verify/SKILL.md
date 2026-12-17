---
name: verify
description: Build, install and drive the Sift Mac app, screenshot each surface and compare it with the approved mockups in docs/design. Use after any change to Sources/ or before reporting a stage done.
---

# Verify Sift

1. Build and install (debug is fine): `scripts/package.sh debug --install` → `/Applications/Sift.app`
   (ad-hoc signed; the Share extension registers via `pluginkit -a`; check with
   `pluginkit -m -v -i com.behkha.sift.share`).
2. Use a seeded test library, never `~/Sift`:
   `python3 scripts/seed-testlib.py $SCRATCH/testlib [light|dark]`
   `pkill -x Sift; open --env SIFT_LIBRARY=$SCRATCH/testlib /Applications/Sift.app`
3. Drive it with URLs (same paths a user takes, no UI automation needed):
   - `open "sift://open?section=today|try|read|build|know|reference|triage|problems|ideas|settings|weekly|small-bets|try-queue|<recipe id>"`
   - `open "sift://capture?kind=Problem|Idea|Link"` (⌥Space does the same)
   - `open "sift://add?url=<encoded>&text=<encoded>"` (what the Share extension sends)
   - Services: `NSPerformService("Save to Sift", pasteboard)` from a scratch Swift script.
4. Screenshot by window: `swift scripts/windows.swift Sift` lists `id layer x y w h`; then
   `screencapture -x -o -l <id> .verify/<name>.png`. Main window 1280x800, capture panel 680x420 (clear below the panel), toast 362x120.
5. Render the mockups: `scripts/render-mockup.sh Today|Main|PanelCard|Capture` → `.verify/mockup-*.png`.
6. Compare in a subagent that returns text only (image analysis never in the lead's context). Known,
   approved differences: system glass sidebar and traffic lights, Briefs sidebar section, peeking cards under
   the Triage card, SF Symbols, locale date order, colour-profile shift of #0A84FF in captures.
7. Computer-use cannot see menu-bar-only apps; `defaults write com.behkha.sift showInDock -bool YES` gives
   Sift a Dock icon so the app_* tools can grant and drive it. Turn it off afterwards.
8. The test library brings a stub `claude` (`claudePath`): default account signed in, others signed out, a fixed Brief;
   the last prompt and arguments land in `last-prompt.txt` and `last-args.txt` there. In a real library `claude -p` must be logged in (`claude /login`) for sorting and Briefs; the app shows the error in the
   Triage panel when it is not.
