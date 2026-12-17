# Known issues

Frequency x harm, each 1-10. Below 5, or older than the change that found them: filed, not fixed.

- 1x5 A delete landing between an Item's load and save (microseconds, or Claude Code's server at the same instant) brings the file back. `Actions.swift`, `Capture.fill`, `Sorter.apply`.
- 1x4 Undo overwrites an Item captured again with the same title on the same day after the delete. `Library.restore`.
- 1x4 A Project set to the home folder matches every repo under it at session start. `Project.init`, `match.py`.
- 1x1 A Brief opened by the link of a deleted Recipe is titled "Project briefs". `BriefView`.
- 3x3 With the project list open, the capture panel stays above other apps until esc. On purpose: it lets a folder be dragged in from Finder.
- 5x2 An Intent page's painted header tints the glass sidebar beside it. System glass over content; no text was unreadable. `IntentPage`.
- 2x2 When Claude changes an Item's next step without its short step, the short one is written again only at the next hourly fill. `Library.edit`.
- 2x3 An Item whose short step Claude cannot write is asked again every hour. `Sorter.fillSteps`.
