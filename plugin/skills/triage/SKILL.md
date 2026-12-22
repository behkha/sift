---
name: triage
description: Run Sift Triage from Claude Code - go through the Items in ~/Sift waiting for the user (status triage), confirm or change each Intent, or drop it. Use when the user types /triage or asks to triage their Sift inbox.
---

# Sift Triage

The library is `~/Sift` (or `$SIFT_LIBRARY`). One markdown file per Item in `items/`, with YAML frontmatter.
Read `~/Sift/README.md` for the field list if you need it. Terms: Item, Intent, Triage, Problem, Idea, Ruled out.
The Intents are the user's own, one file each in `~/Sift/intents/<id>.md` (`list_intents` with the tools): use their
ids and names, never a fixed list.

## Steps

If the Sift MCP tools are there (`list_triage`, `set_intent`, `record_verdict`), use them: step 1 is
`list_triage`, step 4 is `set_intent`, or `record_verdict` with verdict `skip`, per answer, and they commit, so skip step 5.
Otherwise edit the files as written below.

1. Find waiting Items: files in `~/Sift/items/` whose frontmatter has `status: triage`, and `status: sorted` ones
   whose `intent` has no file in `intents/`. Oldest `sorted` date first. If there are none, say "Triage is clear" and stop.
2. For each Item, show one short card: Kind · Source, title, `why`, and `unsure` (Sift's guess, e.g.
   "Sift thinks Try, maybe Read.", "Untouched for 60 days. Keep or drop?" or "Its Intent “Watch” was deleted.").
3. Ask with AskUserQuestion, up to 4 Items per call, one question per Item. Options: Sift's guess first
   (labelled "(Sift's guess)"), the `alt` Intent, then "Drop". The user can type any other Intent.
4. Apply each answer by editing only these frontmatter lines (keep every other line as is):
   - Keep / choose Intent: `intent: <an Intent id>`, `status: sorted`, `confidence: 1.00`, `sorted:` and `touched:` both `<now ISO 8601>`,
     and remove the `unsure:` line.
   - Drop: `status: dropped`, `done: <now ISO 8601>`, and when its Intent's file has a `## Start` part also
     one entry `"<YYYY-MM-DD> skip"` at the end of `tries:` (a JSON list; keep what is in it). It is a no (with zero tries when that is the only entry) and comes back after a while; when the user says why not, the
     words go after `skip` and into `outcome:`. Never delete the file; git keeps history.
5. Commit the edits: `git -C ~/Sift add -A && git -C ~/Sift commit -qm "Triage from Claude Code"`
  .
6. End with one line: how many kept, changed, dropped.

Never run an Item's `command` here. Installing always needs its own confirmation.
