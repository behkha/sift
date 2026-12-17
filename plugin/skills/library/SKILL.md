---
name: library
description: Work with the user's Sift library (~/Sift) from Claude Code - save a link, Problem or Idea; find what they saved about something; set or change an Item's Intent; mark it Done or drop it; show Triage; open an Item in the Sift app. Use when the user asks in plain words, e.g. "save this to Sift", "what did I save about X", "make that a try", "I read it", "open it in Sift".
---

# Sift library

Library: `~/Sift` (or `$SIFT_LIBRARY`). One markdown file per Item in `items/`, YAML frontmatter, git-tracked.
The Sift app mirrors the files and sorts new Items into an Intent about a minute after they appear.
Terms (use them exactly): Item, Intent (read, try, build, know, reference), Triage, Done, Problem, Idea.

## With the Sift MCP tools (preferred)

When the `sift` tools are there, use them; they write the app's own format and commit to git.

| The user says | Tool |
|---|---|
| save this link / note this problem / idea | `save_item` (`kind: problem` or `idea` for their own words; `project` when they tie it to a folder or repo) |
| what did I save about X | `find_items` (`query`; `status: all` to include Done and dropped) |
| tell me more about that one | `get_item` |
| make it a try / change it to read | `set_intent` |
| rename it / change the next step / fix the tags | `edit_item` (only the fields to change) |
| I read it / tried it / built it | `mark_done` |
| drop it | `drop_item` |
| what's in Triage | `list_triage`, then confirm each with `set_intent` or `drop_item` |
| open it in Sift | `open_in_app` (`id`, or `section`) |

Ask before `drop_item` unless the user said drop. Never run an Item's `command`; show it and ask first.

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
  Leave `intent` out; the app sorts `status: new` Items.
- **Find**: `grep -ril "<word>" ~/Sift/items` and read the frontmatter (`title`, `intent`, `status`, `why`, `tags`).
  Open Items have status new, sorted or triage.
- **Set or change Intent**: edit only these lines: `intent: <intent>`, `status: sorted`, `confidence: 1.00`,
  `sorted:` and `touched:` both now; remove the `unsure:` and `done:` lines.
- **Done**: `status: done`, `done: <now>`. **Drop**: `status: dropped`, `done: <now>`. Delete a file only when the user says delete (the app does that too; git keeps it).
- **Commit** each change: `git -C ~/Sift add -A && git -C ~/Sift commit -qm "<what> from Claude Code"`.
- **Open in the app**: `open "sift://open?item=<id>"` (id = file name without `.md`), or
  `open "sift://open?section=today|triage|read|try|build|know|reference|problems|ideas|settings|<recipe id>"`.
