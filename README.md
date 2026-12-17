<img src="docs/images/icon.png" width="96" alt="">

# Sift

A Mac app for the links, problems and ideas you save and then forget. Share something to Sift and Claude Code says what it is for: read, try, build, know or reference. Sift then brings it back when it is useful.

![Today in Sift](docs/images/today.png)

- **Capture** from any app: ⌥Space, the Share menu, or Services → Save to Sift.
- **Sorting** runs about a minute later. Only what Claude is unsure about waits for you in Triage. Fix the title, next step, tags or your own words later with ⌘E.
- **Briefs** turn what you saved into something to read, such as what's new this week or projects for the weekend. Change them or write your own.
- **Claude Code** can search and save too, and shows the saved things that fit the repo you open.

![A list and one Item](docs/images/try.png)

![Capture](docs/images/capture.png)

## You need

- macOS 26 or later (so far run only on macOS 27)
- Apple's Command Line Tools with Swift 6.2 or later: `xcode-select --install`. Xcode is not needed.
- [Claude Code](https://code.claude.com/docs/en/setup), signed in. Sorting and Briefs run on your own Claude plan and count toward its limits.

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

Start a new Claude Code session and ask in plain words, such as "save this to Sift" or "what did I save about SwiftUI". `/sift:triage` and `/sift:brief` do the two regular jobs.

## Your library

Everything is plain markdown in `~/Sift`, kept in its own local git repository.

| | |
|---|---|
| `items/` | one file per saved thing |
| `briefs/`, `stories/` | what Claude wrote from them |
| `recipes/` | how each Brief is made |
| `settings.json` | account, models, your profile |

Sift has no server and no tracking. To read a link, it asks the site itself, GitHub's API for repositories, and [FxTwitter](https://github.com/FxEmbed/FxEmbed) for X posts. What you save goes to Claude through Claude Code.

## Uninstall

Quit Sift, then delete `/Applications/Sift.app`. Remove the plugin with `claude plugin uninstall sift@sift` and `claude plugin marketplace remove sift`. Your library stays in `~/Sift` until you delete it.

## Development

Start with [CLAUDE.md](CLAUDE.md). Terms are in [GLOSSARY.md](GLOSSARY.md), decisions in [docs/adr](docs/adr). To try the app on sample content instead of your own library, quit Sift, then run:

```bash
python3 scripts/seed-testlib.py /tmp/sift-sample
```

```bash
open --env SIFT_LIBRARY=/tmp/sift-sample /Applications/Sift.app
```

## License

[MIT](LICENSE). The skills in `.agents/skills` are from [mattpocock/skills](https://github.com/mattpocock/skills), also [MIT](.agents/skills/LICENSE).
