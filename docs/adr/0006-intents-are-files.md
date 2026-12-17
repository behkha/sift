# Intents are files the user owns, and Problems and Ideas are two of them

The five Intents were fixed in code, so every Item had to fit the author's verbs. Each Intent is now `~/Sift/intents/<id>.md` (2026-12-17), like Recipes (ADR 0005): name, icon, colour, what goes here (the Sorter reads it), what Claude does when the user starts one, and what happens when an Item is left alone. The old five become starters with the same ids.

Problems and Ideas were Kinds with their own sidebar section, so an Idea with Intent build was listed twice. They become starter Intents; the Kind stays, because it protects the user's own words. An Item has one home.

## Considered Options
- Extra user lists beside the fixed five: no migration, but two systems for one thing, and the Sorter would not fill the new ones.
- Only icon and colour editable: easy, but a new Intent would be an empty folder.
- Intents in `settings.json`: long text in JSON, rejected for Recipes already.

## Consequences
An Intent without a Start text is not something you start: no Start, no Done, never on Today. `knowExpiryDays` and `keepOrDropDays` move into the Intents. A deleted Intent's Items go to Triage.
