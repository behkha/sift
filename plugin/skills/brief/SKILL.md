---
name: brief
description: Write a Sift Brief from the ~/Sift library - one of the user's own Briefs (each is a Recipe in ~/Sift/recipes, e.g. "What's new this week", "Weekend projects", "What to try next"), or a project brief for this repo or a build Item. Also add, change or remove a Recipe. Use when the user types /brief (optionally with a Brief's name) or asks what to try, build or know from what they saved.
---

# Sift Brief

Library: `~/Sift` (or `$SIFT_LIBRARY`). Items are `items/*.md` with YAML frontmatter (`kind`, `intent`,
`status`, `title`, `why`, `summary`, `next`, `command`, `story`, `tags`, `project`, `created`). Open (untried) Items have
`status: sorted` or `triage`; `done` works, `dropped` is ruled out. Briefs go to `briefs/`.

## Which Brief

Each Brief the user wants is a Recipe, `recipes/<id>.md`:

```markdown
---
name: "What’s new this week"
from: ["know", "read"]
days: 7
every: sunday
order: 0
---

Merge Items about the same event into one section. 3 to 7 sections.
```

- `from`: Intent ids (files in `intents/`; the starters are read, try, build, ideas, problems, know, reference). Use Items whose `intent` is any of them.
- `days`: only Items created in the last N days. No line means any time. Skip Items with `status: dropped`; with no `days`, skip `done` ones too.
- `every`: `sunday` to `saturday`, `day`, or `never` (only when asked). The app writes it on that day.
- `order`: place in the sidebar; the first is on top.
- The text below is what the user wants written. Follow it.

Match the argument to a Recipe's name or id; with no argument, list the names and ask once. To add, change or remove a
Brief, edit its Recipe file (ask before removing one), then commit.

`project` has no Recipe: a project brief for the current repo, or for a build Item if one is named. Use Items whose
`project` is this repo first. Sections: Goal, Scope Guard (the smallest version worth shipping, what to cut), First
steps, Saved things that help, Risks.

`name` and `about` in `settings.json` say who the user is. Plain words, no hype, no emoji.

## File format (the Sift app reads it; keep it exact)

`~/Sift/briefs/<kind>-<YYYY-MM-DD>[-slug].md`:

```markdown
---
kind: weekly
title: "What’s new this week"
lede: "14 posts, 3 stories"
created: 2026-12-20T09:00:00Z
---

# What’s new this week

14 posts, 3 stories

## Section title

Body, 1-4 sentences.

_6 posts · support.claude.com_

Items: [[2026-12-15-x-someone-123]] [[2026-12-16-github-owner-repo]]
```

`kind` is the Recipe's id, or `project`. List every Item a section uses: the app shows them as its sources. Item ids are file names without `.md`.
After writing, show the user the Brief in short and say where the file is. Do not run any Item's `command`.
