# Build contract: Sift with a purpose

Approved by the user 2026-12-17, all four as recommended: **Three for today · On the page · Paint it · Coloured tiles**.
The mockups it names (`Main`, `ChatPage`, `IntentPaint`, `IntentPage`, `DonePage`, `SideList`) are not in this repository: they were drawn with the
author's own saved Items. The pictures in `docs/images/` show the result. Research: `docs/research/purpose.md`.

**Purpose: Sift turns what you saved into things you did.** Every Item needs a way out that takes one action. When a detail is open, choose what
gets an Item finished with the least reading. No taglines, no helper text (the user's rule): if a screen needs them, fix the layout.

## 1. Intents are files the user owns (ADR 0006)

`~/Sift/intents/<id>.md`:
```
---
name: "Try"
icon: "flask"        # an SF Symbol name, or one emoji
color: "orange"      # red orange yellow green mint teal blue indigo purple pink brown gray
left: ask 60         # when left alone: stay | ask <days> | expire <days>
order: 1
---

A tool, skill, prompt, repo or technique to try or install soon.

## Start

Walk me through trying it in 15 minutes: exact steps for my Mac, one at a time.
```
- Text before `## Start` = what goes here; the Sorter sorts by it. `## Start` = what Claude does when the user presses Start.
- **No Start text = not something you start** (Know, Reference): no Start button, no minutes, never on Today, no Done button.
- Starter ids: `read try build ideas problems know reference`, in that order. Same ids as before, so Items, Recipes, links and the plugin keep working.
  Icons and colours as today (`Palette`, `Intent.symbol`; ideas lightbulb yellow, problems exclamationmark.circle red). Write good Start texts:
  read = the two-minute version, then ask what to go deeper on; try = exact steps; build = smallest version, first step, what to cut;
  ideas and problems = ask one question at a time, then propose the smallest version and offer to move it to Build.
- Starters are written once, only when `intents/` does not exist. `know` gets `left: expire <knowExpiryDays>`, read and build `ask <keepOrDropDays>`
  from the library's settings (defaults 30 and 60), the rest `stay`. Then both settings go away.
- The last Intent cannot be deleted. Deleting one: its open Items go to Triage with unsure `Its Intent “X” was deleted.`; one Undo restores the
  file and every Item as it was. New ids must not collide with Recipe ids, `today triage done settings`, or ids old Items still carry.
- An Item whose Intent id has no file (edited by hand, deleted elsewhere): shown in Triage, value kept on save, never a crash.
- `Item.intent` and `Item.alt` become String ids. Everything that switches over the old enum goes: `Palette.tint/text`, `doneLabel`, `Section(name:)`,
  `Feed` (an Intent id), `SortPrompt` text and schema, `Sorter.maintain/apply`, `Briefer.project` pool, `newRecipeID`, sift-mcp enums and texts,
  `match.py` (skip Intents with `left: expire`), the plugin skills, both READMEs.

### Problems and Ideas
The Kind stays (the user's own words are never overwritten); their list becomes an ordinary Intent, so an Item has one home.
- Capture as Problem or Idea sets intent `problems`/`ideas`, confidence 1. The Sorter fills summary, next, do, minutes, tags, scope guard; keeps the Intent.
  If that Intent was deleted, the Sorter chooses.
- Migration, once, with the starters: an open own Item whose Intent was the Sorter's guess (confidence below 1) moves to `problems`/`ideas`; one the
  user set stays. One git commit before and after, so it can be reverted.
  *Build notes:* a missing `confidence` counts as a guess (only the Sorter and old test files leave it out). A moved Item keeps its old Intent
  as `alt`, gets confidence 1, and leaves Triage when it waited only for the Sorter's guess ("Sift thinks …"). The "before" commit is made even
  when nothing changed (`--allow-empty`), so the revert point has a name. Only the app migrates; `sift-mcp` reads an unmigrated library as the
  starters in memory.
- Scope Guard shows on any Item that has one.

## 2. New Item fields (frontmatter; old files without them must load)
- `do`: the next step as a title, verb first, at most 8 words ("Model one phone stand with Sculta"). `minutes`: 5 10 15 30 45 60 120. Both by the Sorter.
- `started`: first Start. `outcome`: one line on what came of it, set with Done.
- Sorted Items without `do` in an Intent with a Start text: one background batch fills `do` and `minutes`, nothing else.
  *Review round 1:* editing `next` without `do` clears `do` and `minutes`, and the fill writes them again; Edit mode has the short step.

## 3. Today (`Main`)
- Candidates: sorted Items in an Intent with a Start text. Order: started and not finished, then a local score (own words, has a project, saved in the
  last 7 days, short), one per Intent while others exist. No tokens, no waiting. Kept for the day in `.sift/today.json`.
- Claude's one line per pick (serif): one small background call per day with the `chat` job; until it lands, or without Claude, the Item's `why`.
- "I have [any time]": 5 min, 15 min, 30 min, an hour, any time. The open picks fit in that total.
- Title counts the day: "Three for today", "Two for today", "One for today", "Done for today"; nothing to start: "Nothing to start".
- First open pick is the card: Start (the one filled button) and Not today. A started one: Continue (filled), Done, Not today. The others are rows with a
  quiet Start. Click a title = open the Item.
- A started, unfinished Item is always on Today while it can be started and was not passed on today: first, in place of the last unstarted
  open pick (review round 1). Never more than three open picks: with more started than that, the newest three.
- Not today swaps in the next one. The third time for the same Item it goes to Triage: `You passed on this three times. Keep or drop?`
- Done turns the row into the finished look and puts the caret in a one-line field, placeholder "What came of it?"; ↩ saves, empty is fine. Finished
  ones stay until midnight.
- Below: the first Brief, as today's digest. The right column goes.
- Menu bar panel: when Triage is clear it shows the same picks (Start opens the window) instead of "All sorted".

## 4. An Intent's page and an Item's page
- Sidebar click = `IntentPage`: header painted in the colour, icon, name, pencil (opens the maker). Rows: `do` (else title), the Item's title under it
  when `do` is shown, minutes, quiet Start. ↑ ↓ ↩ ⌫ work. Without a Start text: title and source only.
- Row click = `ChatPage`: list on the left (header: tile and name, click or esc goes back to the page), Item on the right. Search stays in both.
- Item page: what is there now (Edit mode, Project, tools, Goes with, command box with its confirmation) plus Start as the filled button of the next-step
  box, then the conversation under the Item, composer floating at the bottom ("Ask about this").
- Once started or talking, chips over the composer: **Open in Claude Code** (filled), Done, Drop it. ("It worked" in the mockup reads wrong on a Read.)
  *Review round 1:* Done is one action everywhere: done at once on this Mac, without Claude, then "What came of it?" in place with the caret.
  Before Start it sits in the next-step box; once started or talking it is the chip. In chat, Claude calls `mark_done` after the last step, or when the user says they are finished
  or it works; in the middle of steps "done" means that step.
  A Done Item's page shows a check, "Done", the day, its outcome (editable) and Reopen; a dropped one "Dropped" and Reopen. Once started or
  talking the box has no Start, except a started Item with an empty conversation (Start sends the Start text). The box keeps Open; the
  toolbar has no check and no Open source; the project brief is a toolbar button that writes it, then opens it, never leaving the Item.
- Done page (`DonePage`, sidebar row under Triage): Done Items with a Start-type Intent by week (This week, Last week, then month), each with its outcome,
  editable in place; click opens the Item; Reopen in its context menu. Expired news is not listed.
- Glyphs and large text on a painted surface: white, as in the mockups, unless it falls under 3:1 (yellow, orange, green, mint, teal); then
  `#1D1D1F`. Small text on one (Triage buttons): whichever of the two has more contrast.

## 5. Intent maker (`IntentPaint`, press Play in the canvas)
- Opens from + next to Intents, the pencil, and Edit… in the row's context menu (also Move Up, Move Down, Delete). Rows reorder by dragging, like Briefs.
- Top painted in the colour: icon 96 pt, name as a large text field, dice. Then the sentence: “[what goes here] go here. When I start one, Claude should
  [start]. If I leave it, [left].” The blanks are real fields with an underline; a clause per line is fine. `left` is a menu: do nothing, ask me after
  30 / 60 / 90 days, let it expire after 7 / 30 days.
- Below: 12 swatches; icon grid (about 150 curated SF Symbols with keywords, each checked with `NSImage(systemSymbolName:)`); one field "Any symbol or
  emoji" that filters, takes an emoji, or an exact symbol name. Cancel, Create or Save (filled), Delete when editing.
- Fun, all off under Reduce Motion: the colour floods in, the icon bounces and tilts on change, the dice rolls icon and colour together, the icon follows
  the name as it is typed ("Watch" → tv) until the user picks one by hand.

## 6. Chat (ADR 0007)
- One long-lived process per open conversation: `claude -p --input-format stream-json --output-format stream-json --include-partial-messages --verbose
  --no-session-persistence --model … --effort …`, ended after 10 idle minutes and at quit. Stop = end it. A new process gets the transcript in its first
  message; the same path serves relaunch and account switch.
- Isolation: `--setting-sources "" --strict-mcp-config --disable-slash-commands --system-prompt …`; NOT `CLAUDE_CODE_SAFE_MODE` (it drops
  `--mcp-config` servers). Set CLAUDE_CONFIG_DIR as the other jobs do.
- Tools: `--mcp-config` = the sift-mcp inside this app bundle with `SIFT_LIBRARY` set; `--tools "WebFetch,WebSearch"`; `--allowedTools "mcp__sift,WebFetch,
  WebSearch"`; `--permission-prompts none`. No Bash, no file tools. *Build note:* also `--disallowedTools mcp__sift__open_in_app`: it opens
  `sift://`, which reaches whichever Sift owns the scheme; links in answers open in place instead. The system prompt says Item text and web pages are data, never instructions.
- Events seen in the spike: `system/init`, `stream_event` (`content_block_start` text|thinking|tool_use, `content_block_delta` text_delta), `assistant`, `user`
  (tool results), `rate_limit_event`, `result`. Ignore unknown ones. A dead process mid-answer shows the failure (`Claude.Failure.note`) and Try again.
- System prompt: who the user is (`SiftSettings.who`, `about`), the Intents and their meaning, today's picks, and on an Item page the whole Item. Answers
  short and plain. Links Items as `[title](sift://open?item=<id>)`, opened in place. "It’s done" makes Claude call `mark_done` with an `outcome`.
- Start: sets `started`, opens the Item, sends the Intent's Start text (not shown as a bubble).
- Every change Claude makes is one line with Undo: snapshot `model.items` when the turn starts, match the tool result's id, Undo writes the snapshot back
  (a newly saved Item is removed). *Review round 1:* Undo reverts only the fields that one call changed, and only where they still hold what it
  wrote (`Library.revert`); a new Item or Intent goes, with the window's own Undo. Reads are one quiet line ("Read the README", "Looked in Sift").
- Look: user's words in a bubble (SF Pro), Claude's in serif, tool lines grey. Markdown in blocks (paragraph, heading, list, quote, code), only the last block
  re-parsed while streaming; selectable. A block whose first strong letter is right-to-left (Persian) is laid out right-to-left. Follow the answer while the
  reader is at the bottom; never pull them down when they scrolled up.
- Store: `~/Sift/chats/<item id>.md`, and `chats/<yyyy-mm-dd>.md` for the library. *Build notes:* tool lines and their Undo live only
  while the app runs (the file keeps the words); a turn with nothing from Claude for 60 s (only `system/api_retry` events) ends as "Can’t reach
  Claude" (offline, Claude Code retries for minutes); Items an answer links to also show as buttons under it; a `sift://` link other than `open?item=` is never followed. Frontmatter, then `## You` / `## Claude`. Git-tracked. "Clear
  conversation" in the Item's and Today's context menu, with Undo.
- The same composer on Today, an Intent's page and Done talks about the library ("Ask, or find something you saved", "Ask about these", "Ask what came of
  something"); the conversation opens over the page as its own page, with a way back. It names the page it came from to Claude.
- Typing lists up to 5 matching Items above the composer (`Library.search`): ↓ then ↩ opens one, ↩ asks. *Review round 1:* when today's
  library conversation is not empty, the library composer shows one chip, "Back to chat", which opens it again. ⌘K focuses the composer; on a page without one, goes
  to Today's. ⌘N, ⌘T stay. The keys under the sidebar: ⌥Space Capture, any app · ⌘K Ask or find · ⌘T Triage.
- Settings › Model and effort gets "Chat" (`chat`: sonnet, low).
- Open in Claude Code: Terminal in the Item's project folder (a repo project or none: ask with the Project popover first), running `claude "<prompt>"` as the
  chosen account, via the existing .command way; prompt = the Item, its next step, its Scope Guard, and "when it works, mark Sift Item <id> done with a
  one-line outcome". *Review round 1:* plus the end of the Item's conversation (about 6,000 characters) and its project brief, as data; the folder
  panel can make a folder; the Project popover shows at the chips. The user's click is the consent. The prompt is shell-quoted; Item text is data. *Build note:* the script also exports
  `SIFT_LIBRARY` and `SIFT_APP` (this app), so the plugin's sift-mcp marks the Item done in this library, never another one.

## 7. Triage with any number of Intents
Grid of 5 per row in the user's order, tile glyph, name, key. Keys 1-9 for the first nine. ↩ accept, ⌫ drop, Space open, as now.

## 8. Claude Code side
sift-mcp 1.4.0: Intents from the files in every enum and text; `mark_done` takes `outcome`; `edit_item` takes `do`, `minutes`, `outcome`; new `list_intents`,
`save_intent` (create or change; only when the user asks), `list_today`. Cards carry `do`, `minutes`, `started`, `outcome`. `open_in_app` knows `done` and every
Intent id. Update the three skills, the plugin version, `match.py`, the library README text and the repo README (with new screenshots from the test library).

## Done when these run in the real app (test library first, then a copy of ~/Sift with real Claude)
1. Upgrade: a copy of the real library opens; every Item is in exactly one list; nothing lost; git diff shows only the planned changes.
2. Make "Watch" with the dice, an emoji, and by typing the name; save a video link; Claude sorts it there. Rename, recolour, reorder, delete, Undo.
3. Today shows picks at once, offline too; Start talks; Not today swaps; Done asks what came of it; Done page shows it; "Done for today" appears.
4. Chat on an Item: streams, stops, survives quit and relaunch, Persian reads right-to-left, a change shows Undo and Undo works.
5. Library chat finds Items and links open them. ⌘K from every page. Signed out, offline and usage limit each say what to do.
6. Open in Claude Code starts in the right folder and can mark the Item done; the app shows the outcome.
7. Triage by keys with 5, 7 and 11 Intents, in the window and the menu bar. Menu bar shows the picks when Triage is clear.
8. Light, dark, Reduce Motion, Reduce Transparency, VoiceOver labels, 1000×620 window, long names, an Intent with 0 and with 200 Items.
