<img src="docs/images/icon.png" width="96" alt="">

# Sift

A Mac app that turns the links, problems and ideas you save into things you did. Share something to Sift and Claude Code sorts it into one of your Intents (Read, Try, Build, Ideas, Problems, or lists you make) with a next step that takes one sitting. Each day Sift picks up to three to start.

![Today in Sift](docs/images/today.png)

- **Capture** from any app: ⌥Space, the Share menu, or Services → Save to Sift.
- **Sorting** runs about a minute later. Only what Claude is unsure about waits for you in Triage. Fix the title, next step, tags or your own words later with ⌘E.
- **Today** picks up to three things to start, in the time you have. Start one and Claude walks you through it on the Item's page; say it's done and Sift keeps what came of it.
- **Intents** are yours: make one with its own colour, icon and what Claude should do when you start one.
- **Chat**: ask about one Item, or ask and find across everything you saved (⌘K). Every change Claude makes shows with Undo.
- **Briefs** turn what you saved into something to read, such as what's new this week or projects for the weekend. Change them or write your own.
- **Claude Code** can search, save and finish Items too, opens an Item in its project folder, and shows the saved things that fit the repo you open.

![An Intent's page](docs/images/try.png)

![An Item and its conversation](docs/images/chat.png)

![Making an Intent](docs/images/intent.png)

![Capture](docs/images/capture.png)

## You need

- macOS 26 or later (so far run only on macOS 27)
- Apple's Command Line Tools with Swift 6.2 or later: `xcode-select --install`. Xcode is not needed.
- [Claude Code](https://code.claude.com/docs/en/setup), signed in. Sorting, Briefs, Today's lines and chat run on your own Claude plan and count toward its limits.

## Install

There is no download yet, so each Mac builds its own copy. Clone this repository:

```bash
git clone https://github.com/behkha/sift.git && cd sift
```

Build and install:

```bash
scripts/package.sh release --install
```

This puts Sift in `/Applications`. If Sift is already there, it is closed and replaced. Then:

```bash
open /Applications/Sift.app
```

1. Press ⌥Space and save your first link. Sift runs in the menu bar; click its icon for Triage, the main window and Settings.
2. Open Settings. Check that your Claude account is signed in, and fill in About you: Claude reads it when it sorts and writes.
3. For the Share menu, turn Sift on in System Settings → General → Login Items & Extensions → Sharing.

To update, run `git pull` and the install command again.

Build it on the Mac that will use it. The app is signed for local use only, so macOS blocks a copy sent to another Mac.

## Claude Code plugin

In the same folder, after installing the app:

```bash
claude plugin marketplace add ./
```

```bash
claude plugin install sift@sift
```

Start a new Claude Code session and ask in plain words, such as "save this to Sift", "what did I save about SwiftUI", "what's on today" or "it works, mark it done". `/sift:triage` and `/sift:brief` do the two regular jobs.

## Your library

Everything is plain markdown in `~/Sift`, kept in its own local git repository.

| | |
|---|---|
| `items/` | one file per saved thing |
| `intents/` | your Intents: name, icon, colour, what goes there, what Claude does when you start one |
| `chats/` | your conversations with Claude |
| `briefs/`, `stories/` | what Claude wrote from them |
| `recipes/` | how each Brief is made |
| `settings.json` | account, models, your profile |

Sift has no server and no tracking. To read a link, it asks the site itself, GitHub's API for repositories, and [FxTwitter](https://github.com/FxEmbed/FxEmbed) for X posts. What you save goes to Claude through Claude Code.

## Uninstall

Quit Sift, then delete `/Applications/Sift.app`. Remove the plugin with `claude plugin uninstall sift@sift` and `claude plugin marketplace remove sift`. Your library stays in `~/Sift` until you delete it.

## Development

Start with [CLAUDE.md](CLAUDE.md). Terms are in [GLOSSARY.md](GLOSSARY.md), decisions in [docs/adr](docs/adr). To try a build on sample content beside your own Sift, build the dev app and open it on a sample library (it brings a stub `claude`, so it spends no tokens):

```bash
scripts/package.sh debug --dev && python3 scripts/seed-testlib.py /tmp/sift-sample
```

```bash
open -n --env SIFT_LIBRARY=/tmp/sift-sample "dist/Sift Dev.app"
```

A library made by an older Sift moves to Intent files the first time a new build opens it, with a git commit before and after.

## License

[MIT](LICENSE). The skills in `.agents/skills` are from [mattpocock/skills](https://github.com/mattpocock/skills), also [MIT](.agents/skills/LICENSE).
