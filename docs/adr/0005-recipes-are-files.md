# Each kind of Brief is a Recipe file the user owns

Sift is going to other people, and the three built-in Briefs ("This week in AI", "Small bets", "Try queue") only fit the author. What a Brief reads, how far back, when, and its instructions now live in `~/Sift/recipes/<id>.md`, so a user, or Claude Code, can add, change, reorder and delete them (2026-12-17). The three became starter Recipes with clearer names and keep their old ids, so Briefs already written still belong to them. Who the user is moved from the prompts to `name` and `about` in `settings.json`.

The app copies the starters only into a library with no `recipes/` folder: a starter the user deleted never comes back.

## Considered Options
- Recipes in `settings.json`: one file, but long instructions in JSON are hard to edit by hand or by Claude Code (ADR 0002).
- A query language for what a Brief reads: more exact, but a few Intents and a time span cover every Brief so far; the instructions do the rest.
- Built-ins as an override layer in the app: allows "reset", needs tombstones for deleted ones.

## Consequences
The project brief has no Recipe, because it is written from one build Item. `sift://open?section=` takes a Recipe id.
