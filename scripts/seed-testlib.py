#!/usr/bin/env python3
"""Seeds a throwaway Sift library with the approved mockups' sample content, for visual checks.
Usage: python3 scripts/seed-testlib.py <dir> [light|dark] [--intents 5|7|11] [--many] [--old] [--noes 0|1|10|60] [--answered]
  --intents N  how many Intents (7 starters; 5 drops Know and Reference; 11 adds four of the user's own)
  --many       200 more Items in Try (long lists)
  --noes N     how many noes: 10 by default (the mockups'), 0 for the first day, 60 for a long wall
  --answered   the month's retest already got its verdict
  --old        a library from before Intents were files (no intents/, old settings), to check the migration
Then: open -g -n --env SIFT_LIBRARY=<dir> --env SIFT_QUIET=1 "dist/Sift Dev.app"   (scripts/package.sh debug --dev)
Never point it at ~/Sift."""
import datetime, json, os, sys
T = os.path.abspath(sys.argv[1])
assert not T.rstrip("/").endswith("/Sift"), "refusing to seed the real library"
args = sys.argv[2:]
mode = next((a for a in args if a in ("light", "dark")), "light")
count = int(args[args.index("--intents") + 1]) if "--intents" in args else 7
old = "--old" in args
noes = 0 if old else int(args[args.index("--noes") + 1]) if "--noes" in args else 10
for d in ("items", "briefs", "stories", "recipes", "chats") + (() if old else ("intents",)):
    os.makedirs(f"{T}/{d}", exist_ok=True)
now = datetime.datetime.now(datetime.UTC)
iso = lambda h: (now - datetime.timedelta(hours=h)).strftime("%Y-%m-%dT%H:%M:%SZ")
# A date so many months back, as people remember it: "2024-02", or "2023" with year=True.
def back(months, year=False):
    y, m = divmod(now.year * 12 + now.month - 1 - months, 12)
    return str(y) if year else f"{y}-{m + 1:02d}"
RAW = ("kind", "intent", "status", "source", "alt")
def item(id, **f):
    if old:
        f.pop("do", None); f.pop("minutes", None); f.pop("started", None); f.pop("outcome", None)
    body = f.pop("_body", "")
    out = ["---"]
    for k, v in f.items():
        if v is True: out.append(f"{k}: true")
        elif isinstance(v, list): out.append(f"{k}: {json.dumps(v, ensure_ascii=False)}")
        elif isinstance(v, (int, float)): out.append(f"{k}: {v}")
        elif k in RAW: out.append(f"{k}: {v}")
        else: out.append(f"{k}: {json.dumps(v, ensure_ascii=False)}")
    open(f"{T}/items/{id}.md", "w").write("\n".join(out + ["---", ""]) + "\n" + body)

# Intents: the starters as the app writes them, plus the user's own.
STARTERS = [
    ("read", "Read", "book", "blue", "ask 60", "Worth reading in full later: long-form writing and deep explanations.",
     "Give me the two-minute version: what it says, in plain words, and the one part worth my time. Then ask what I want to go deeper on."),
    ("try", "Try", "flask", "orange", "stay", "A tool, skill, prompt, repo or technique to try or install soon.",
     "Walk me through trying it in 15 minutes: exact steps for my Mac, one at a time. Show any command before I run it, and wait for me after each step."),
    ("build", "Build", "hammer", "purple", "ask 60", "Something to build: a project, or a Problem or Idea worth one.",
     "Help me build the smallest version that works: say what it is in one line, what to cut, and the first step I can do now. One step at a time."),
    ("ideas", "Ideas", "lightbulb", "yellow", "stay", "My own Ideas: possible solutions or products, often for a Problem.",
     "Ask me one question at a time until the idea is clear. Then propose the smallest version worth making, and offer to move it to Build."),
    ("problems", "Problems", "exclamationmark.circle", "red", "stay", "My own Problems: small everyday annoyances, noted before any solution exists.",
     "Ask me one question at a time about when it happens and what it costs me. Then propose the smallest fix, and offer to move it to Build."),
    ("know", "Know", "newspaper", "gray", "expire 30", "News worth knowing this week. Most news posts go here.", ""),
    ("reference", "Reference", "bookmark", "teal", "stay", "Docs and resources to look up when needed.", ""),
]
EXTRA = [
    ("watch", "Watch", "tv", "pink", "ask 30", "Videos and talks I want to see, not music.", "Tell me the best ten minutes, with timestamps."),
    ("cook", "Cook", "🍳", "green", "stay", "Recipes I want to make.", "Give me the shopping list, then the steps one at a time."),
    ("gifts", "Gifts", "gift", "indigo", "stay", "Gift ideas for people I know.", ""),
    ("a-very-long-intent-name", "Things to read on a long flight someday", "airplane", "brown", "stay", "Long reads for travel.",
     "Give me the two-minute version first."),
]
intents = STARTERS[:5] if count <= 5 else STARTERS + EXTRA[:max(0, count - 7)]
if not old:
    for n, (id, name, icon, color, left, about, start) in enumerate(intents):
        s = f'---\nname: {json.dumps(name, ensure_ascii=False)}\nicon: {json.dumps(icon, ensure_ascii=False)}\ncolor: "{color}"\nleft: {left}\norder: {n}\n---\n\n{about}\n'
        if start: s += f"\n## Start\n\n{start}\n"
        open(f"{T}/intents/{id}.md", "w").write(s)

# Triage (PanelCard.dc.html)
item("t1", title="Thread: how one team runs eval suites on every prompt change", kind="post", intent="try", alt="read", status="triage", source="x", url="https://x.com/a/status/1", why="A setup you could copy for your Claude Code skills.", unsure="Sift thinks Try, maybe Read.", confidence=0.55, created=iso(9), sorted=iso(9))
item("t2", title="twitter-web-exporter", kind="repo", intent="reference", alt="know", status="triage", source="github", url="https://github.com/prinsss/twitter-web-exporter", why="Exports X bookmarks from the web app. Useful only if you go back to bookmarking.", unsure="Sift thinks Reference, maybe Know.", confidence=0.5, created=iso(8), sorted=iso(8))
item("t4", title="Adopting Liquid Glass", kind="article", intent="read", alt="reference", status="triage", source="web", url="https://developer.apple.com/documentation/TechnologyOverviews/adopting-liquid-glass", why="Where glass belongs and where it does not.", unsure="Sift thinks Read, maybe Reference.", confidence=0.6, created=iso(6), sorted=iso(6))

# Today's picks and Try (Main, IntentPage, ChatPage)
SCULTA = "A 1.7 MB headless 3D engine with a CLI and an MCP server. Agents write short commands and get meshes, GLB files and PNG previews."
item("sculta", title="Sculta: pure-Rust 3D modeling engine for AI agents", kind="repo", intent="try", status="sorted", source="github", url="https://github.com/wrong-nebula/sculta", why="Its MCP server lets Claude Code make 3D parts without the 953 MB Blender install.", summary=SCULTA, next="Install the binary, add its MCP server to Claude Code, and ask for one phone stand.", **{"do": "Model one phone stand with Sculta"}, minutes=15, tags=["3d", "mcp", "rust"], created=iso(20), sorted=iso(20))
item("habits", title="20 habits from an agent engineer's 4.5-hour stream", kind="post", intent="read", status="sorted", source="x", url="https://x.com/a/status/20", author="@agent_engineer", why="How an agent engineer really works, from a stream you don't have to watch.", summary="A recap of a 4.5-hour stream boiled down to 20 habits.", next="Read the recap and pick two habits to try this week.", **{"do": "Pick two habits from the 20"}, minutes=10, created=iso(30), sorted=iso(30))
item("currency", title="Give the budget app's entries a currency", kind="idea", intent="build", status="sorted", source="you", confidence=1, why="Debts and credits come in more than one currency.", summary="A currency per entry in the budget app.", next="Add a currency field to the entry model.", **{"do": "Give budget entries a currency"}, minutes=45, scope_guard="A plain dropdown with 3 to 5 currencies and a default. No exchange rates.", project="~/Programming/budget", created=iso(40), sorted=iso(40))
item("thinkui", title="ThinkUI: real UI references for coding agents over MCP", kind="link", intent="try", status="sorted", source="web", url="https://thinkui.xyz", why="Real screens for Claude Code to copy from.", **{"do": "Spend ThinkUI's 12 free calls on one screen"}, minutes=30, created=iso(50), sorted=iso(50))
item("treg", title="Pay-per-call company intel API for agents", kind="link", intent="try", status="sorted", source="web", url="https://treg.to", why="Company, people and hiring data per call, no plan.", **{"do": "Check how treg connects to Claude Code"}, minutes=10, created=iso(60), sorted=iso(60))
item("voicestudio", title="VoiceStudio: local open-source ElevenLabs alternative", kind="repo", intent="try", status="sorted", source="github", url="https://github.com/debpalash/voicestudio", why="Voice cloning and dictation, fully on your Mac.", **{"do": "Dictate one note with VoiceStudio"}, minutes=15, created=iso(70), sorted=iso(70))
item("repos20", title="20 open-source repos to rebuild a landing page", kind="post", intent="try", status="sorted", source="x", url="https://x.com/a/status/2", author="@page_builder", why="Components, motion, fonts and color for agents.", **{"do": "Restyle one page with three of the 20 repos"}, minutes=45, created=iso(80), sorted=iso(80))
item("p1", title="I lose track of everything I save from X", kind="problem", intent="problems", status="sorted", source="you", confidence=1, why="Noted three times.", **{"do": "Note when it happened last"}, minutes=5, created=iso(300), sorted=iso(300))
item("i1", title="A share-to-inbox Mac app", kind="idea", intent="ideas", status="sorted", source="you", confidence=1, why="Saves from any app in one keystroke.", **{"do": "Sketch the capture panel"}, minutes=30, created=iso(200), sorted=iso(200))
item("s4", title="Run Claude Code headless", kind="docs", intent="reference", status="sorted", source="web", url="https://code.claude.com/docs/en/headless", why="claude -p on your own subscription.", created=iso(90), sorted=iso(90))
item("k1", title="X API is now pay per use", kind="post", intent="know", status="sorted", source="x", url="https://x.com/a/status/9", why="Reading your bookmarks is billed per item now.", story="x-api-pay-per-use", created=iso(12), sorted=iso(12))
# Long title, right-to-left words, no `do` yet (the background fill writes it).
item("long", title="A very long title about why small teams that ship every day keep their eval suites tiny, boring, fast and close to the code they test", kind="article", intent="read", status="sorted", source="web", url="https://example.com/long", why="A long one, to check that nothing clips.", next="Read the part on test sizes.", created=iso(100), sorted=iso(100))
item("fa", title="یادداشت صوتی را به متن تبدیل کن", kind="idea", intent="ideas", status="sorted", source="you", confidence=1, why="ایده‌ای به فارسی، برای بررسی متن راست به چپ.", **{"do": "یک یادداشت کوتاه را امتحان کن"}, minutes=15, created=iso(110), sorted=iso(110))
# Done, with outcomes (DonePage.dc.html): today, yesterday, this week, last week, last month; and expired news (not listed).
item("d1", title="Try the “open an issue” prompt", kind="prompt", intent="try", status="done", source="you", **{"do": "Add the issue prompt to CLAUDE.md"}, outcome="Claude opened two issues and stayed on task. It’s in my CLAUDE.md now.", created=iso(100), sorted=iso(100), started=iso(3), done=iso(1))
item("d2", title="Dictate one note with Whisper Turbo", kind="repo", intent="try", status="done", source="github", url="https://github.com/a/whisper", outcome="Good enough for voice notes. Keeping it.", created=iso(200), sorted=iso(200), done=iso(26))
item("d3", title="Shape the file attachment idea", kind="idea", intent="ideas", status="done", source="you", outcome="Images only, one per message. Moved to Build.", created=iso(300), sorted=iso(300), done=iso(60))
item("d4", title="Read the Liquid Glass guide", kind="article", intent="read", status="done", source="web", url="https://developer.apple.com/a", outcome="Glass only on chrome; content stays solid.", created=iso(400), sorted=iso(400), done=iso(24 * 9))
item("d5", title="Set up a menu bar app without Xcode", kind="skill", intent="try", status="done", source="github", url="https://github.com/b/skills", outcome="Works with SwiftPM and a package script.", created=iso(900), sorted=iso(900), done=iso(24 * 35))
item("d6", title="Old news that expired", kind="post", intent="know", status="done", source="x", url="https://x.com/a/status/old", created=iso(24 * 40), sorted=iso(24 * 40), done=iso(24 * 5))
# Ten noes (docs/design/retest/options.html): from life and from the library, 1 to 3 tries, one Never.
def tried(*t): return [f"{d} no{' ' + w if w else ''}" for d, w in t]
def no(id, title, why, tries, minutes, step, months, kind="thing", **f):
    item(id, title=title, kind=kind, status="dropped", source=f.pop("source", "you"), outcome=why, tries=tries, minutes=minutes,
         created=iso(24 * 20), sorted=iso(24 * 20), done=iso(24 * 20 if kind == "thing" else 24 * 30 * months), **{"do": step}, **f)
if noes >= 1:
    item("whisperfa", title="Whisper large-v3-turbo, Persian", kind="repo", intent="reference", status="sorted", source="web", url="https://example.com/whisper-persian", why="A speech model trained on Persian.", summary="A Whisper model fine-tuned on Persian. Word error rate 6.9 %, about one word in fifteen.", created=iso(24 * 3), sorted=iso(24 * 3))
    speech = dict(title="Local Persian speech-to-text", kind="thing", source="you", minutes=30, created=iso(24 * 20), sorted=iso(24 * 20), **{"do": "Transcribe one five-minute voice memo"})
    if "--answered" in args:
        item("no-speech", status="done", outcome="Two names wrong in a five-minute clip.", started=iso(3), done=iso(1), _body="Persian speech-to-text on my Mac, one word in four wrong",
             tries=tried((back(44), "Lost half the names."), (back(34), "One word in four came out wrong.")) + [now.strftime("%Y-%m-%d") + " works Two names wrong in a five-minute clip."], **speech)
        os.makedirs(f"{T}/.sift", exist_ok=True)
        json.dump({"month": now.strftime("%Y-%m"), "pick": "no-speech", "picked": iso(5), "passed": [], "looked": [], "later": False}, open(f"{T}/.sift/month.json", "w"))
    else:
        item("no-speech", status="dropped", outcome="One word in four came out wrong.", done=iso(24 * 20), _body="Persian speech-to-text on my Mac, one word in four wrong",
             now="About one in fifteen, say the makers of a Persian Whisper.", changed=["whisperfa"],
             tries=tried((back(44), "Lost half the names."), (back(34), "One word in four came out wrong.")), **speech)
if noes >= 10:
    no("no-3d", "3D modelling", "Gave up in Blender's menus.", tried((back(63), ""), (back(57), ""), (back(49), "Gave up in Blender's menus.")), 45, "Model one phone stand", 49, changed=["sculta", "thinkui"], now="Agents write short commands and get meshes back, says Sculta.")
    no("no-freelancer", "Hiring a freelancer", "Explaining took longer than doing it.", tried((back(45), "Explaining took longer than doing it.")), 60, "Give one small job to one person", 45)
    no("no-cold", "Selling by cold message", "12 messages to shops, no answers.", tried((back(39), "12 messages to shops, no answers.")), 60, "Send three messages with a drawing", 39, changed=["treg"], now="Company and hiring data per call, no plan, says treg.")
    no("no-videos", "Short videos every day", "Nobody watched past the first second.", tried((back(30), "Nobody watched past the first second.")), 120, "Cut one video from an old one", 30, changed=["repos20"], now="Components and motion ready for agents, says a post.")
    no("no-running", "Running before work", "Too tired by ten.", tried((back(38), ""), (back(23), "Too tired by ten.")), 45, "Run twenty minutes on a Saturday", 23)
    no("no-tts", "Local text-to-speech", "Sounded like a robot.", tried((back(21), "Sounded like a robot.")), 45, "Read one page aloud with it", 21, changed=["voicestudio"], now="Voice cloning fully on your Mac, says VoiceStudio.")
    no("no-motion", "Motion graphics in code", "Every render took an evening.", tried((back(13), "Every render took an evening.")), 60, "Render one five-second title", 13, changed=["repos20"], now="Motion parts ready to use, says a post.")
    no("no-memory", "Memory for coding agents", "It remembered the wrong things.", tried((back(12), ""), (back(4), "It remembered the wrong things.")), 45, "Turn it on for one project", 4, kind="repo", source="github", url="https://example.com/agent-memory", intent="try", changed=["habits"], now="A handoff note does the same, says an agent engineer.")
    no("no-trading", "Day trading", "Lost two months of pay in a week.", tried((back(67), "Lost two months of pay in a week.")), 60, "Never", 67, never=True)
for n in range(max(0, noes - 10)):
    t = ["یادگیری ویولن پیش از خواب", "A very long thing I once ruled out because it took more evenings than anything else that whole year", "Meal kits", "Standing desk", "Newsletter"][n % 5]
    no(f"no-more-{n:02d}", f"{t} {n + 1}", ["", "Took too long.", "حوصله‌ام نرسید."][n % 3], ["? no"] if n % 7 == 0 else ["2022 skip Too dear."] if n % 7 == 1 else tried((back(2 + n % 60), "Took too long.")), [10, 30, 60][n % 3], "Try it once", 2 + n % 60)
if "--many" in args:
    for n in range(200):
        item(f"many-{n:03d}", title=f"Tool number {n + 1} to try someday", kind="repo", intent="try", status="sorted", source="github", url=f"https://github.com/many/tool-{n}", why="One of many, to check long lists.", **{"do": f"Install tool {n + 1}"}, minutes=[5, 10, 15, 30][n % 4], created=iso(500 + n), sorted=iso(500 + n))

# Briefs (Today's digest)
def brief(id, kind, title, lede, body):
    open(f"{T}/briefs/{id}.md", "w").write(f'---\nkind: {kind}\ntitle: "{title}"\nlede: "{lede}"\ncreated: {iso(1)}\n---\n{body}')
brief("weekly-test", "weekly", "What’s new this week", "14 posts, 3 stories", """
## 20 lessons from an agent engineer's stream

A 4.5-hour stream boiled down to 20 habits. The handoff note at the end of the day is the one to try first.

Items: [[habits]]

## X API is now pay per use

No tiers or minimums. Reading your own bookmarks is billed per item, with a spend cap you set per cycle.

Items: [[k1]]
""")
def recipe(id, name, frm, every, order, text, days=None):
    d = f"days: {days}\n" if days else ""
    open(f"{T}/recipes/{id}.md", "w").write(f'---\nname: {json.dumps(name, ensure_ascii=False)}\nfrom: {json.dumps(frm)}\n{d}every: {every}\norder: {order}\n---\n\n{text}\n')
recipe("weekly", "What’s new this week", ["know", "read"], "sunday", 0, "Merge Items about the same event into one section.", 7)
recipe("small-bets", "Weekend projects", ["problems", "ideas", "try", "reference"], "sunday", 1, "Pair my Problems and Ideas with tools I saved.")
recipe("try-queue", "What to try next", ["try"], "sunday", 2, "Order these by what is most useful to try next.")

# A stub `claude`: the default account signed in, others signed out. It answers each job by its schema without
# spending tokens; the last prompt and arguments land in last-prompt.txt and last-args.txt. Chat (stream-json) is
# answered by claude-stub-chat.py.
stub = f"{T}/claude-stub"
open(stub, "w").write("""#!/bin/bash
D="$(dirname "$0")"
if [ "$1 $2" = "auth status" ]; then
  [ -n "$CLAUDE_CONFIG_DIR" ] && { echo '{"loggedIn": false}'; exit 1; }
  echo '{"loggedIn": true, "email": "sam@example.com", "subscriptionType": "max"}'; exit 0
fi
echo "$@" > "$D/last-args.txt"
# Open in Claude Code runs `claude "<prompt>"` in Terminal: note where and with what, then end.
case "$1" in -*) ;; *) { pwd; echo "CLAUDE_CONFIG_DIR=$CLAUDE_CONFIG_DIR"; printf '%s\n' "$1"; } > "$D/last-claudecode.txt"; echo "Stub Claude Code ran in $(pwd)."; exit 0;; esac
case " $* " in *" stream-json "*) exec python3 -I "$D/claude-stub-chat.py" "$@";; esac
cat > "$D/last-prompt.txt"; sleep 1
exec python3 -I "$D/claude-stub-answer.py" "$*" "$D/last-prompt.txt"
""")
os.chmod(stub, 0o755)
open(f"{T}/claude-stub-answer.py", "w").write(r'''import json, re, sys
args, prompt = sys.argv[1], open(sys.argv[2]).read()
ids = re.findall(r'<item id="([^"]+)">', prompt)
# An Item whose text says "answers <no's id>" changes that no; "invents" makes up a number, which Sift must refuse.
m = re.search(r"answers (no-[a-z0-9-]+)", prompt)
change = [{"id": m.group(1), "now": "Now 99 % right, says the stub." if "invents" in prompt else "It works on a plain Mac now, says the maker."}] if m else []
if '"scope_guard"' in args:  # sorting
    out = {"items": [{"id": i, "title": "", "kind": "link", "intent": ("watch" if "youtube" in prompt or "video" in prompt else "try"),
        "confidence": 0.9, "alt": "read", "why": "Sorted by the stub.", "summary": "A stub summary.", "next": "Open it.",
        "do": "Open it and look for ten minutes", "minutes": 10, "command": "", "scope_guard": "", "tags": ["stub"], "related": [], "story": "", "changes": change} for i in ids]}
elif '"changed_by"' in args:  # reading noes written as one line
    out = {"noes": []}
    for i, line in re.findall(r'<no id="([^"]+)">\n([^\n]*)', prompt):
        head, _, rest = line.partition(",")
        years = re.findall(r"(?:19|20)\d\d(?:-\d\d)?", line)
        n = 3 if "three times" in line else 2 if "twice" in line else 0 if "never tried" in line else 1
        whens = (["?"] * n + years)[-n:] if n else []
        out["noes"].append({"id": i, "title": " ".join(head.split()[:6]).rstrip("."), "reason": rest.strip().capitalize(),
            "tries": [{"when": w, "words": ""} for w in whens], "when": years[-1] if years else "?", "do": "Try it once more", "minutes": 15,
            "changed_by": ["sculta"] if "blender" in line.lower() else [], "now": "Agents write short commands and get meshes, says Sculta." if "blender" in line.lower() else ""})
elif '"quote"' in args:  # the month's look on the web
    out = {"now": "It costs half of what it did, says the maker.", "url": "https://example.com/", "quote": "now at half the price"}
elif '"now"' in args:  # the same link saved again
    out = {"now": "The page now says it works on a plain Mac."}
elif '"lines"' in args:  # Today's lines
    # Each pick's own why, as a line: reads naturally in screenshots.
    blocks = dict(re.findall(r'<item id="([^"]+)">(.*?)</item>', prompt, re.S))
    whys = {i: m.group(1) for i, b in blocks.items() if (m := re.search(r'why: ([^\n]*)', b))}
    out = {"lines": [{"id": i, "line": whys.get(i, "Worth one sitting today.")} for i in ids]}
elif '"do"' in args:  # next steps
    blocks = dict(re.findall(r'<item id="([^"]+)">(.*?)</item>', prompt, re.S))
    nexts = {i: m.group(1) for i, b in blocks.items() if (m := re.search(r'next step: ([^\n]*)', b))}
    out = {"items": [{"id": i, "do": " ".join(nexts.get(i, "Open it and look").rstrip(".").split()[:8]), "minutes": 15} for i in ids]}
elif '"lede"' in args:  # a Brief
    out = {"lede": "1 section", "sections": [{"title": "Stub section", "body": "Written by the stub.", "meta": "1 post", "items": ["sculta"]}]}
else:  # ⌘↩ in the capture panel
    out = {"title": "A clearer title from the stub", "why": "Why, from the stub.", "kind": "idea"}
print(json.dumps({"is_error": False, "structured_output": out}))
''')
open(f"{T}/claude-stub-chat.py", "w").write(r"""import json, re, subprocess, sys, time
# Answers Sift's chat like `claude -p --input-format stream-json` does (events as seen with claude 2.1.330), with no
# tokens. Words in the message pick the answer: "works", "still no" and "never" call the real sift-mcp record_verdict (so Undo can be checked),
# "find" calls find_items, "persian" answers in Persian, "slow" streams slowly (for Stop), "die" exits mid-answer,
# "signed out" fails as a signed-out account does. "die" exits once; Try again then gets an answer. Anything else: a short markdown answer.
args = sys.argv[1:]
def arg(name):
    return args[args.index(name) + 1] if name in args else ""
system = arg("--system-prompt")
mcp = json.loads(arg("--mcp-config") or "{}").get("mcpServers", {}).get("sift", {})
item = (re.search(r'<item id="([^"]+)">', system) or [None, ""])[1]
def out(o): print(json.dumps(o, ensure_ascii=False), flush=True)
def ev(e): out({"type": "stream_event", "event": e})
def say(text, pause=0.03):
    ev({"type": "content_block_start", "index": 0, "content_block": {"type": "text", "text": ""}})
    for i in range(0, len(text), 12):
        ev({"type": "content_block_delta", "index": 0, "delta": {"type": "text_delta", "text": text[i:i + 12]}}); time.sleep(pause)
    ev({"type": "content_block_stop", "index": 0})
def tool(name, inp):
    tid = "toolu_stub_%d" % int(time.time() * 1000)
    ev({"type": "content_block_start", "index": 0, "content_block": {"type": "tool_use", "id": tid, "name": "mcp__sift__" + name, "input": {}}})
    ev({"type": "content_block_delta", "index": 0, "delta": {"type": "input_json_delta", "partial_json": json.dumps(inp)}})
    ev({"type": "content_block_stop", "index": 0})
    reqs = [{"jsonrpc": "2.0", "id": 1, "method": "initialize", "params": {"protocolVersion": "2025-06-18"}},
            {"jsonrpc": "2.0", "id": 2, "method": "tools/call", "params": {"name": name, "arguments": inp}}]
    r = subprocess.run([mcp["command"]], input="\n".join(json.dumps(x) for x in reqs) + "\n", capture_output=True, text=True,
                       env=dict(mcp.get("env", {}), PATH="/usr/bin:/bin"))
    text = ""
    for line in r.stdout.splitlines():
        m = json.loads(line)
        if m.get("id") == 2: text = m["result"]["content"][0]["text"]
    out({"type": "user", "message": {"role": "user", "content": [{"tool_use_id": tid, "type": "tool_result", "content": [{"type": "text", "text": text}]}]}})
out({"type": "system", "subtype": "init", "tools": ["WebFetch", "WebSearch"]})
for line in sys.stdin:
    try: text = json.loads(line)["message"]["content"]
    except (ValueError, KeyError): continue
    open(__file__.rsplit("/", 1)[0] + "/last-chat.txt", "w").write(text)
    last = text.lower().rsplit("</conversation>", 1)[-1]
    if "signed out" in last:
        out({"type": "result", "subtype": "success", "is_error": True, "result": "Not logged in · Please run /login"}); continue
    flag = __file__.rsplit("/", 1)[0] + "/died-once"
    if "die" in last and not __import__("os").path.exists(flag):
        open(flag, "w").write("1"); say("Starting to answer, and then"); sys.exit(1)
    verdict = "never" if "never" in last else "no" if "still no" in last else "works" if "works" in last or "done" in last else ""
    if verdict and item and "i ruled this out" not in last:
        tool("record_verdict", {"id": item, "verdict": verdict, "words": "Two names wrong in a five-minute clip."}); say("Noted.")
    elif "find" in last:
        tool("find_items", {"query": "voice"}); say("One fits: [VoiceStudio](sift://open?item=voicestudio). It dictates on your Mac.")
    elif "persian" in last or "فارسی" in last:
        say("بله. این مدل صدا را به متن تبدیل می‌کند و روی مک شما کار می‌کند.\n\nاول یک یادداشت کوتاه ضبط کنید.")
    elif "i ruled this out" in last:
        say("The same test as last time, one five-minute voice memo:\n\n1. Install whisper.cpp with Homebrew. I’ll show the command first.\n2. Download the Persian model, 1.6 GB.\n3. Run your memo through it and count the wrong words.\n\nUnder one in ten, and this no was out of date.")
    elif "slow" in last:
        say("This answer comes in slowly, so Stop can end it. " * 12, pause=0.25)
    else:
        say("Yes, and it needs no Blender. One command to check, then one prompt:\n\n```\nclaude mcp list\n```\n\n- Ask for a 70 mm phone stand.\n- Keep it if the preview looks right.")
    out({"type": "result", "subtype": "success", "is_error": False, "result": "ok"})
""")

s = {"claudePath": stub, "name": "Sam", "about": "I build small Mac tools.", "appearance": mode}
if old: s.update(knowExpiryDays=30, keepOrDropDays=60)
json.dump(s, open(f"{T}/settings.json", "w"), indent=2)
print(T)
