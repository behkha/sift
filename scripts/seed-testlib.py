#!/usr/bin/env python3
"""Seeds a throwaway Sift library with the approved mockups' sample content, for visual checks.
Usage: python3 scripts/seed-testlib.py <dir>   then   open --env SIFT_LIBRARY=<dir> /Applications/Sift.app
Never point it at ~/Sift."""
import datetime, json, os, sys
T = os.path.abspath(sys.argv[1])
assert not T.rstrip("/").endswith("/Sift"), "refusing to seed the real library"
for d in ("items", "briefs", "stories"):
    os.makedirs(f"{T}/{d}", exist_ok=True)
now = datetime.datetime.now(datetime.UTC)
iso = lambda h: (now - datetime.timedelta(hours=h)).strftime("%Y-%m-%dT%H:%M:%SZ")
def item(id, **f):
    out = ["---"]
    for k, v in f.items():
        if isinstance(v, list): out.append(f"{k}: {json.dumps(v)}")
        elif isinstance(v, (int, float)): out.append(f"{k}: {v}")
        elif k in ("kind", "intent", "status", "source", "alt"): out.append(f"{k}: {v}")
        else: out.append(f"{k}: {json.dumps(v, ensure_ascii=False)}")
    open(f"{T}/items/{id}.md", "w").write("\n".join(out + ["---", ""]) + "\n")
# Triage (PanelCard.dc.html)
item("t1", title="Thread: how one team runs eval suites on every prompt change", kind="post", intent="try", alt="read", status="triage", source="x", url="https://x.com/a/status/1", why="A setup you could copy for your Claude Code skills.", unsure="Sift thinks Try, maybe Read.", confidence=0.55, created=iso(9), sorted=iso(9))
item("t2", title="twitter-web-exporter", kind="repo", intent="reference", alt="know", status="triage", source="github", url="https://github.com/prinsss/twitter-web-exporter", why="Exports X bookmarks from the web app. Useful only if you go back to bookmarking.", unsure="Sift thinks Reference, maybe Know.", confidence=0.5, created=iso(8), sorted=iso(8))
item("t3", title="Every new repo starts with the same 20 minutes of setup", kind="problem", intent="build", alt="reference", status="triage", source="you", why="Noted while starting Sift. Second time this month.", unsure="Sift thinks Build, maybe a Small Bet.", confidence=0.6, created=iso(7), sorted=iso(7))
item("t4", title="Adopting Liquid Glass", kind="article", intent="read", alt="reference", status="triage", source="web", url="https://developer.apple.com/documentation/TechnologyOverviews/adopting-liquid-glass", why="Where glass belongs and where it does not. Needed for Sift.", unsure="Sift thinks Read, maybe Reference.", confidence=0.6, created=iso(6), sorted=iso(6))
# Try list and detail (Main.dc.html)
item("p1", title="I lose track of everything I save from X", kind="problem", intent="build", status="sorted", source="you", why="Noted three times.", created=iso(300), sorted=iso(300))
item("i1", title="Sift", kind="idea", intent="build", status="sorted", source="you", why="A share-to-inbox Mac app.", tags=["sift", "macos"], created=iso(200), sorted=iso(200))
item("s1", title="grill-with-docs", kind="skill", intent="try", status="sorted", source="github", url="https://github.com/mattpocock/skills", why="Interview skill that writes ADRs and a glossary as it goes.", summary="Interviews you about a plan one round at a time, gives a recommended answer for every question, and writes the glossary and decision records as answers settle.", next="Install it for all projects. You used it once today, only in this project's folder.", command="npx skills@latest add mattpocock/skills -g --skill=grill-with-docs", related=["p1", "i1"], created=iso(2), sorted=iso(2))
item("s2", title="KeyboardShortcuts", kind="repo", intent="try", status="sorted", source="github", url="https://github.com/sindresorhus/KeyboardShortcuts", why="User-rebindable global hotkeys for Mac apps. Needed for the capture panel.", next="Needed by the capture hotkey", tags=["swift", "macos", "hotkeys"], created=iso(26), sorted=iso(26))
item("s3", title="Review a diff as a staff engineer", kind="prompt", intent="try", status="sorted", source="x", url="https://x.com/a/status/3", why="Findings ranked by severity, each confirmed in the code.", next="Paste into your review skill", created=iso(27), sorted=iso(27))
item("s4", title="Run Claude Code headless", kind="docs", intent="try", status="sorted", source="web", url="https://code.claude.com/docs/en/headless", why="claude -p on your own subscription. How Sift sorts.", tags=["claude-code", "automation"], created=iso(50), sorted=iso(50))
item("s5", title="LiquidGlassReference", kind="repo", intent="try", status="sorted", source="github", url="https://github.com/conorluddy/LiquidGlassReference", why="Every SwiftUI glass API with a short example.", tags=["swiftui", "liquid-glass", "macos"], created=iso(75), sorted=iso(75))
item("s6", title="macOS SwiftPM app packaging", kind="skill", intent="try", status="sorted", source="github", url="https://github.com/Dimillian/skills", why="Builds a .app without Xcode. Try before Sift stage 1.", tags=["swift", "macos", "packaging"], created=iso(98), sorted=iso(98))
# Briefs (Today.dc.html)
def brief(id, kind, title, lede, body):
    open(f"{T}/briefs/{id}.md", "w").write(f'---\nkind: {kind}\ntitle: "{title}"\nlede: "{lede}"\ncreated: {iso(1)}\n---\n{body}')
brief("weekly-test", "weekly", "This week in AI", "14 posts, 3 stories", """
## Claude Code headless runs still use your plan

The plan to move claude -p and Agent SDK usage to a separate credit is paused. Scripts on your login keep drawing from the same 5-hour and weekly limits.

_6 posts · support.claude.com_

Items: [[s4]] [[s3]] [[i1]] [[s5]] [[gone]]

## X API is now pay per use

No tiers or minimums. Reading your own bookmarks is billed per item, with a spend cap you set per cycle.

_5 posts · docs.x.com_

## Liquid Glass refreshes on rebuild in macOS 27

Apps built with the 27 SDK pick up the new glass look and the system-wide glass slider without code changes.

_3 posts · developer.apple.com_

Items: [[s5]]
""")
brief("small-bets-test", "small-bets", "Small bets", "1 bet", """
## A share-to-inbox Mac app

Problem you noted 3 times: “I lose track of everything I save from X.” You saved KeyboardShortcuts and a SwiftPM packaging skill that cover half of it.

Items: [[p1]] [[s2]] [[s6]]
""")
brief("try-queue-test", "try-queue", "Try queue", "3 to try", """
## grill-with-docs

Install for all projects

Items: [[s1]]

## KeyboardShortcuts

Needed by the capture hotkey

Items: [[s2]]

## Review-a-diff prompt

Paste into your review skill

Items: [[s3]]
""")
# Two Items tied to projects, and a stub `claude` (signed-in default account, everything else signed out).
item("x1", title="Add file attachment to chat-app", kind="idea", intent="build", status="sorted", source="you", why="Documents and images with a message.", project="sam/chat-app", created=iso(30), sorted=iso(30))
stub = f"{T}/claude-stub"
open(stub, "w").write("""#!/bin/bash
if [ "$1 $2" = "auth status" ]; then
  [ -n "$CLAUDE_CONFIG_DIR" ] && { echo '{"loggedIn": false}'; exit 1; }
  echo '{"loggedIn": true, "email": "sam@example.com", "subscriptionType": "max"}'; exit 0
fi
cat > "$(dirname "$0")/last-prompt.txt"; echo "$@" > "$(dirname "$0")/last-args.txt"; sleep 1
echo '{"is_error": false, "structured_output": {"lede": "1 section", "sections": [{"title": "Stub section", "body": "Written by the stub.", "meta": "1 post", "items": ["s1", "i1"]}]}}'
""")
os.chmod(stub, 0o755)
s = {"claudePath": stub, "name": "Sam", "about": "I build small Mac tools.", "appearance": sys.argv[2] if len(sys.argv) > 2 else "light"}
json.dump(s, open(f"{T}/settings.json", "w"))
print(T)
