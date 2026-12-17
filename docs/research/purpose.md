# Purpose round: research (2026-12-17)

## What daily use showed
Things were saved and opened, and none were finished. Nothing in the app did the next step, nothing asked what came of it, Today repeated a weekly
Brief, and no search covered the whole library.

## Pinterest (signed-in Chrome, 11 searches, 14 useful pins opened) · https://www.pinterest.com/pin/<id>/
- 1068127236650575620 Sonder: one question, a short list, then what got done today -> Today.
- 4597893825607470592: week strip, then only two big actions.
- 1136033074784764785: weekly insights instead of streaks.
- 242912973648768802: a swiped card swings from a pivot below it (50% 165%) -> Triage motion, later.
- 658721883045369723 Mosaic: the chosen icon fills with the chosen colour, live -> Intent maker.
- 4607534372841732160 Notion icon picker: filter, Random -> the dice.
- 638596422182862848 Craft colour sheet. 383861568247007766 colour bands -> an Intent's page header.
- 350577152264839701 chat panel with its source on top -> option B for chat.
- 662240320254606840 Codex for Mac: one list, each entry its own icon. 825988387960028661 Quark sidebar.
Products read: Sunsama (a day that starts and ends), Things Today, Apple Reminders list editor, Readwise Ghostreader (answers link to their
sources, own prompts), Raycast AI, mymind ("Serendipity": old saves come back to keep or drop).
Not reached or not checked: Arc's picker, Dia, Amie, Bear, Day One, Dribbble, Mobbin, Behance.
Avoid: purple glowing chat screens, streak counters, dashboard tiles, frosted glass everywhere.

## Open source
- opcode (claudia), ClaudeCodeSDK: one `claude -p --resume` per turn, stop by killing the process, history read from Claude's own session files;
  opcode skips permissions. Not copied: our spike shows a long-lived `--input-format stream-json` process answers follow-ups in 1.7 s, and Claude's
  session files belong to one account, which Sift lets the user switch. So: long-lived process, our own markdown transcript, kill to stop.
- xnth97/SymbolPicker (MIT): bundled name lists, substring search. We take the idea, not the 4,000 names: about 150 curated symbols with keywords,
  each checked with `NSImage(systemSymbolName:)`, plus emoji, 12 colours.
- Karakeep issue #863: people ask to chat with bookmarks because "we keep bookmarking… but do not have time to fully read it".

## Chat spike (claude 2.1.330)
`--setting-sources "" --strict-mcp-config --mcp-config <sift-mcp> --system-prompt …`: tools connect in 0.2 to 0.4 s, no CLAUDE.md or rules leak in
(checked on the default account too). Safe mode drops `--mcp-config` servers, so chat cannot use it.
