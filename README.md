<img src="docs/images/icon.png" width="96" alt="">

# Sift

A Mac app for the things you ruled out, and the things you have not tried yet.

What you expect too much of, you try, and find out. What you expect too little of, you stop trying, so a wrong no stays. Sift keeps each no with its reason, its date and how often you tried, watches what has changed since, and brings one a month back.

![This month in Sift](docs/images/month.png)

- **This month** shows one no worth another try: Then, what went wrong; Now, what is different. Try it again, take another one, or say Never when a bad end would really hurt. Below it are up to three first tries for the day.
- **Write down a no** in your own words, from anywhere: "cold emails, 12 sent, no answers, 2023". Claude reads the tries, the date and the reason out of it.
- **Ruled out** shows every no on a time line, cooling with age. Something new you save can change one: Claude compares it with your reasons.
- **Untried** is one list of the links, problems and ideas you saved, each with a next step that takes one sitting. Start one and Claude walks you through it on its page.
- **A try ends in one word**: Works, No or Never, with a line on what happened. Works is not checked again.
- **Capture** from any app: ⌥Space, the Share menu, or Services → Save to Sift. Claude sorts it about a minute later; only what it is unsure about waits for you in Triage.
- **Intents** say what you mean to do with a thing: Read, Try, Build, Ideas, Problems, or ones you make, with their own icon and what Claude should do when you start one.
- **Chat**: ask about one thing, or ask and find across everything you saved (⌘K). Every change Claude makes shows with Undo.
- **Briefs** turn what you saved into something to read, such as what's new this week or projects for the weekend. Change them or write your own.
- **Claude Code** can save, search, write down a no and record how a try went, opens a thing in its project folder, and shows the saved things that fit the repo you open.

![Ruled out, on a time line](docs/images/ruled-out.png)

![A no on its own page](docs/images/no.png)

## You need

- macOS 26 or later (so far run only on macOS 27)
- Apple's Command Line Tools with Swift 6.2 or later: `xcode-select --install`. Xcode is not needed.
- [Claude Code](https://code.claude.com/docs/en/setup), signed in. Sorting, reading a no, looking up what changed, Briefs and chat run on your own Claude plan and count toward its limits.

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

1. The window opens on "What have you ruled out?". Write down a few, or press Later.
2. Press ⌥Space and save your first link. Sift runs in the menu bar; click its icon for Triage, the main window and Settings.
3. Open Settings. Check that your Claude account is signed in, and fill in About you: Claude reads it when it sorts and writes.
4. For the Share menu, turn Sift on in System Settings → General → Login Items & Extensions → Sharing.

To update, run `git pull` and the install command again, then restart every open Claude Code session: one that started with an older Sift loses the tries of a no when it saves it.

Build it on the Mac that will use it. The app is signed for local use only, so macOS blocks a copy sent to another Mac.

## Claude Code plugin

In the same folder, after installing the app:

```bash
claude plugin marketplace add ./
```

```bash
claude plugin install sift@sift
```

Start a new Claude Code session and ask in plain words, such as "save this to Sift", "what did I save about SwiftUI", "I gave up on cold emails last year, write it down", "what should I try again" or "it works". `/sift:triage` and `/sift:brief` do the two regular jobs.

## Your library

Everything is plain markdown in `~/Sift`, kept in its own local git repository.

| | |
|---|---|
| `items/` | one file per thing: what it is, every try, and why it was a no |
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
