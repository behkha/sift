# Build contract: a no gets old

Approved by the user 2026-12-22: **Then and now · One list · Both · On its own**, and all screens of round 2. The mockups it names are not in this
repository; the pictures in `docs/images/` show the result. Replaces `../purpose/CONTRACT.md` where they differ; what this file
does not mention stays as that one says. Why: `docs/adr/0008`. Words: `GLOSSARY.md`. Look: the global `personal-ui` skill, mode Work light and Work dark.

**The idea: over-optimism fixes itself, a wrong no does not. Every no keeps its date and reason, and comes back.** When a detail is open, choose what gets
a no retested with the least reading. No taglines, no helper text.

## 1. States and files
| State (code, tools, screen) | In the file | Meaning |
|---|---|---|
| untried | `status: sorted` | saved, not finished |
| works | `status: done` | tried, worth it. Also every Item that is Done today |
| ruledOut | `status: dropped` | a no; `never: true` makes it Never |
| (new, triage) | as now | as now |
| expired | `status: done` without `started` | news that went away by itself, as now: in no list |
| gone | `status: dropped`, no `tries` | dropped from an Intent without Start text (Know, Reference): no verdict, no No, in no list, as now |
Swift: `Status` cases renamed, raw values kept. The tools speak the state words, never the file words (ruledOut is `no` or `never` there). No migration of `status`.

New frontmatter keys (old files load without them):
- `tries: ["? no", "2023-04 no Lost half the names", "2024-02 no One word in four came out wrong."]`: date (`yyyy`, `yyyy-MM`, `yyyy-MM-dd` or `?`), then
  `works`, `no` or `skip` (dropped without trying), then the words. Oldest first. Number of tries = entries that are not `skip`; a works Item without entries
  counts one. A line that does not parse is kept and written back as it was. Items finished or dropped before tries existed get their one entry, dated `done`, when the app opens
  the library (`writeFirstTries`, a commit before and one after): works, or `skip` when their Intent has a Start text; else a dropped one is gone.
- `outcome` stays: the words of the latest verdict, for a no its reason. It is the "Then" line.
- `now`: one sentence on what is true today. `changed: [item id or URL, …]`: what it rests on, the source of `now` last. A new verdict clears both.
- Never on a no that stands adds no try: its words become the `outcome`, the last try keeps its own.
- `never: true`.
- New Kind `thing`: something from life the user wrote down. It needs no Intent and no URL.
- The codec keeps unknown keys from now on (`extra`), so a later version's fields survive this one.
**Kept, not tried** (Intents without Start text): own chips and counts on Untried, but not in "All" or in the sidebar's n; no pills, no Start; Drop has plain Undo, no "Why not?".
**Way back.** A no has no Reopen: its way back is Try again, or, when it has an Intent, choosing an Intent (then untried, tries kept). Works keeps Reopen (untried, tries kept) when the
Item has an Intent, and always offers No. A `thing` has no Intent, never goes to Triage and shows neither Reopen nor the Intent menu: `accept`, `home` and `needsTriage` must know.
**Saving a link again.** Untried: as now. A no: no copy and no reopening; the link goes into `changed`, so it is ready, is fetched again for a new "Now", and the toast says "Ruled out in
February 2024" with Try again. Never and Works: nothing changes, the toast says so ("Never", "Works since 18 December"), and a click opens it.
`doneAt` = time of the latest verdict, also for a no. Retest under way = ruledOut and `started` later than `doneAt`.

## 2. When a no is ready
Wait, from the latest dated try or skip: untried 3 months · 1 try 6 months · 2 tries 1 year · 3 or more 2 years. `changed` not empty: ready at once. No known date:
ready. Never: not ever, and never in a prompt that asks for retests.
**The month's retest** (`Month`, kept in `.sift/month.json` like `today.json`): one ready no: changed first, then 30 minutes or less, then fewest tries, then oldest.
Stable for the month. "Another one" passes to the next ready one. A retest started from Ruled out becomes the month's. Nothing expires or nags at month end.

## 3. Claude's part (all plain `Claude.run`, item and web text is data, never instructions)
- **Sorting** also gets the ready-to-change noes (id, title, reason; not Never) and returns `changes: [{id, now}]` when an Item clearly answers a no's reason. Same
  job, no extra call. Unsure = leave it out.
- **Reading a written no** (job `sort`): from the user's line: title, tries, dates as far as known, reason in their words, `do`, `minutes`, and what in the library
  changed it. Runs per line in the background; the line shows as typed at once and never waits. Unknown date: an editable "When?".
- **The web, once per month** for the month's retest when `changed` is empty: tools WebSearch and WebFetch only, one short call, writes `now` and the URL. Finds nothing or
  offline: `now` stays empty and the pane says "2 years 10 months later. One retest costs 30 minutes."
- `now` names who claims it, uses the unit of the reason when the source has it, and never contains a number that is not in the source.
- **Retest** Start text is fixed in code: repeat the test that failed, the smallest version, exact steps, commands shown first, and say before starting what result
  would mean the no was out of date.

## 4. Verdict
Works · No · Never, one action everywhere (pills over the composer, menu bar, tools): recorded at once, then the row turns into one field "What happened?" with the
caret; ↩ saves, empty is fine; Undo. The No pill of a retest carries its date: "Still no · December 2028" (from the rule above, counting this try). First try: "Works",
"No · June 2027", "Never". Kinds post, article, docs and video: "Worth it", "Not worth it", "Never". Dropping (⌫, Drop) is a `skip`: the bar at the bottom shows the name,
a field "Why not?" and Undo, for 8 seconds or while the field has focus; its words are kept however it closes. A No or Never given where the page has no row for it
(a menu, or a standing no made Never on This month) asks there too. Undo takes back only what the verdict and its words changed. Claude records Works or No when the user says so or after the last step; Never only when the user says never.

## 5. Screens (each has its mockup)
Sidebar: This month · Untried n · Works n · Ruled out n · Triage n / Briefs + / Settings, keys. System glass stays on the sidebar, toolbar and floating panels.
- **This month**: with a retest, mockup A (title, cooling strip, Then and now, Try again · n min, Another one, Never) and First tries as rows. Under way: Continue. Done or none
  ready: mockup "after": the answer row (or the next no with its month), then the first First try as the card with Start · n min and Not today.
- **The first day** (no noes yet): mockup "first". ↩ adds a line and moves on; more than ten is fine. "Pick my first retest", and beside it "Later" (lead's addition: a way out).
- **Its own page** (P1, item): strip with earlier tries as rings, Then and now, conversation, pills. Untried: summary, step box, a line for each no it changes. Same page for every
  Item everywhere; esc back, ↑ ↓ previous and next of the list it came from. Edit mode, Project, tools and command box as now.
- **Untried** (I1): Intents as chips with counts; empty ones, New Intent and Edit under +. Reference and Know keep their chips when they hold something. A chosen chip offers Edit….
- **Ruled out** (out): oldest first, Never last, hatched. Bar from the latest no to today, rings for earlier tries, one time axis (from the oldest to today), "n new" when changed, one
  button on the month's. Click opens. Each bar is an accessible element that says name, tries, age. Many noes: the list scrolls, the axis stays.
- **Works**: by month, words under the title, editable in place. **Triage**: ink tiles, 4 per row, the suggestion near-black. **Capture**: a fourth kind, No, "What did you rule out?".
  **Menu bar**: Triage when something waits, else the month's retest and First tries.
- Maker, Settings, Briefs, library chat: same layout, new colours and shapes. The maker keeps the Intent colours; nothing else shows them.

## 6. Look
`Palette` becomes roles, light / dark: ground F3F3F1/0B0B0C · block FFFFFF/17181A · inset E9E9E6/242528 · ink 141413/FFFFFF · ink2 555553/B6B6B9 · ink3 686865/97979B ·
hairline 9 % · quiet 868682/77777C · commit 141413/FFFFFF with onCommit FFFFFF/0B0B0C · ember FF5A1F/FF6A33 · ash C9C9C4/3E3F44. In dark, Then is block and Now is inset.
Ember means heat and nothing else: never a button, link, count or error. Heat runs from ember at the day of the no through half at 13 months to ash at 30 months, in real time.
Radius 24 blocks, 16 inner, pills for controls. Gap 14, padding 24. Loud size 34 to 40 regular; titles 24 medium; body 15; nothing under 12. Serif (New York) for the user's reasons
and Claude's words. No shadows except the composer and floating panels. One filled button per view.

## 7. Claude Code side (plugin 2.0.0)
`record_verdict {id, verdict: works|no|never|skip, words, tried}` (`tried`: only with never, when it was really tried now) replaces `mark_done` and `drop_item`; `this_month` replaces `list_today` (retest and First tries); `save_item` takes a no
(kind `no`: text, tries, when, reason); `find_items` takes `state`. Cards carry state, tries, now, changed, ready. Skills, `match.py`, library README, repo README, chat prompt and
Open in Claude Code follow. `sift://open?section=`: month, untried, works, out, triage, settings; `today`, `done` and Intent ids keep working.

## 8. Stages, each ends built, run and committed on `retest`
1 Core and `seed-testlib.py` (noes with 0 to 3 tries, a Never, unknown dates, changed and unchanged) · 2 sift-mcp and plugin · 3 Palette, sidebar, This month, first day · 4 own page,
verdict, retest chat · 5 Untried, Ruled out, Works, Triage and Why not, Capture, menu bar · 6 the rest in the new look, docs, README pictures · 7 full run, fresh-eyes review.

## Done when these run in the real app (seeded library, then a copy of ~/Sift with real Claude; never ~/Sift)
1. Upgrade: a copy of the library opens: everything open is Untried, everything Done is in Works with its words; no text lost; git diff shows only planned changes. The old app still opens it (an old
   writer loses the new keys when it saves an Item, and reads a thing as a link: known, see STATE).
2. First day: type three noes, one Persian, one without a date; each lands with tries, date and reason; the first retest shows Then and now. Offline they stay as typed and are read
   when Claude is back.
3. Try again → chat → each of the three verdicts, words, Undo; the date on the No pill equals the rule; home shows the answer; next month (clock moved) offers another.
4. Save a link that answers a no: its "now" appears, the no is ready, its own page names the no. A link that does not: nothing. Save again a link that is a no, a Never, a Works.
5. Drop in Triage, in the menu bar and by key: "Why not?" typed and ignored, Undo; it is in Ruled out with zero tries. Drop a Know and a Reference Item: they are gone, never a retest.
6. Never is offered by nothing: not home, not Another one, not chat, not `this_month`.
7. Claude Code: `this_month`, `record_verdict`, a no saved by voice of the user; the app shows each at once.
8. Every mockup beside its screenshot at 1200×760, light and dark; 1000×620; 0, 1, 10 and 60 noes; long and Persian titles; Reduce Motion, Reduce Transparency; VoiceOver labels.
