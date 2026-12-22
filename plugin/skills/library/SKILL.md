---
name: library
description: Work with the user's Sift library (~/Sift) from Claude Code - save a link, Problem, Idea or something they ruled out; find what they saved or ruled out; set or change an Item's Intent; record how a try went (works, no, never) with one line, or drop it; show this month's retest, first tries and Triage; make or change an Intent; open an Item in the Sift app. Use when the user asks in plain words, e.g. "save this to Sift", "what did I save about X", "make that a try", "it works", "that was a waste, note it", "I gave up on cold emails last year, write it down", "what should I try again", "make a Watch list", "open it in Sift".
---

# Sift library

Library: `~/Sift` (or `$SIFT_LIBRARY`). One markdown file per Item in `items/`, YAML frontmatter, git-tracked.
The Sift app mirrors the files and sorts new Items into an Intent about a minute after they appear.
Terms (use them exactly): Item, Intent, Start, Untried, Try, Verdict, Works, No, Never, Ruled out, Retest, Triage, Problem, Idea.
The idea behind Sift: a no gets old. Every Item is untried until a verdict: Works, or a No that keeps its date, reason
and number of tries and comes back to be tried again after a while, or at once when something saved answers its reason.
Never (a serious downside) does not come back: do not suggest trying it.
Intents are the user's own lists, one file each in `intents/<id>.md` (starters: read, try, build, ideas, problems,
know, reference). Each says what goes there and, under `## Start`, what Claude does when the user starts one; an
Intent without a Start text holds things to keep, not try, so its Items get no verdict.

## With the Sift MCP tools (preferred)

When the `sift` tools are there, use them; they write the app's own format and commit to git.

| The user says | Tool |
|---|---|
| save this link / note this problem / idea | `save_item` (`kind: problem` or `idea` for their own words; `project` when they tie it to a folder or repo) |
| I tried X once, it was no good / I gave up on X | `save_item` with `kind: no`; `tries`, `when`, `reason` only as they said them |
| what did I save about X | `find_items` (`query`; `state: all` to include Works and Ruled out) |
| did I ever try X / why not X | `find_items` (`state: no`; also `never`) |
| tell me more about that one | `get_item` |
| make it a try / change it to read | `set_intent` (`list_intents` for the ids) |
| rename it / change the next step / fix the tags or the date of a no | `edit_item` (only the fields to change; `do` is the step as a short title) |
| it works / it was worth it | `record_verdict` `works`, with `words`: what happened, one line, in their words |
| no good / not worth it / still no | `record_verdict` `no`, with `words`: the reason |
| never again, that is dangerous | `record_verdict` `never`, only when they say never; `tried: true` when they just tried it |
| drop it, not interested | `record_verdict` `skip` (with `words` when they say why not) |
| what's in Triage | `list_triage`, then confirm each with `set_intent` or `record_verdict` `skip` |
| what should I try again / try next | `this_month` (the retest, with how to run it, and first tries) |
| make a Watch list / change what goes in Try | `save_intent`, only when they ask |
| open it in Sift | `open_in_app` (`id`, or `section`: month, untried, works, out, triage, an Intent id or a Brief) |

Ask before `skip` unless the user said drop, and never guess a verdict. Never run an Item's `command`; show it and ask first.

## Without the tools (Sift.app missing or tools off)

- **Save a link**: `open "sift://add?url=<percent-encoded URL>&text=<percent-encoded note>"`. The running app
  saves, fetches and sorts it, and dedupes a link already saved. Plain text with no URL in `sift://add` becomes an Idea.
- **Save a Problem** (or an Idea while the app is closed): write `items/<YYYY-MM-DD>-<slug>.md` (slug: lowercase
  ASCII words joined by `-`, at most 48 characters; add `-2`, `-3` if taken) exactly like this:

  ```
  ---
  title: "<first line, at most 120 characters, JSON-quoted>"
  kind: problem
  status: new
  source: you
  project: "<~/folder or owner/repo, only when the user names one>"
  created: <now, ISO 8601 UTC, e.g. 2026-12-15T16:34:44Z>
  ---

  <the user's full words, only when longer than the title>
  ```
  For a Problem add `intent: problems` and `confidence: 1.00` (an Idea: `intent: ideas`), so it shows in its list at once;
  for anything else leave `intent` out. The app sorts `status: new` Items.
- **Save a no**: `items/<YYYY-MM-DD>-<slug>.md` with `title`, `kind: thing`, `status: dropped`, `source: you`,
  `created:` and `done:` both now, `tries: ["? no"]`, and the user's words as the body. The app reads tries, dates and reason
  from them.
- **Find**: `grep -ril "<word>" ~/Sift/items` and read the frontmatter (`title`, `intent`, `status`, `why`, `tags`).
  In the files `status` keeps its old words: new, sorted (untried), triage, done (works), dropped (ruled out).
- **Set or change Intent**: edit only these lines: `intent: <id of a file in intents/>`, `status: sorted`, `confidence: 1.00`,
  `sorted:` and `touched:` both now; remove the `unsure:`, `done:`, `never:`, `now:` and `changed:` lines; `tries:` stays. Was it
  ruled out or did it work, remove `started:` and `outcome:` too (its words stand in `tries:`).
- **Verdict**: add one entry to the end of `tries` (a JSON list, oldest first): `"<YYYY-MM-DD> works <words>"`, `"<date> no <words>"`,
  or `"<date> skip <words>"` for a drop; then `status: done` for works, else `status: dropped`; `done: <now>`,
  `outcome: "<the same words>"`, and remove `now:` and `changed:`. Works without a `started:` line also gets `started: <now>`.
  For works and no remove a `never:` line. Never: `never: true` as well; on one that is ruled out already and was not tried again, add
  no entry and leave `done:`. An Intent without a Start text: a drop is only `status: dropped`, `done: <now>`. Delete a file only when the user says delete (the app does that too; git keeps it).
- **Commit** each change: `git -C ~/Sift add -A && git -C ~/Sift commit -qm "<what> from Claude Code"`.
- **Open in the app**: `open "sift://open?item=<id>"` (id = file name without `.md`), or
  `open "sift://open?section=month|untried|works|out|triage|settings|<intent id>|<recipe id>"`.
