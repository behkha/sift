#!/usr/bin/env python3
"""SessionStart hook: show up to 5 untried Sift Items that clearly fit the current repo.

Once per day per repo. Prints nothing when nothing matches (or on any error), so a session
never starts noisier than it should. Library: $SIFT_LIBRARY or ~/Sift.
Run by hand to debug: echo '{"cwd": "/path/to/repo"}' | python3 match.py --debug
"""
import datetime
import json
import os
import re
import subprocess
import sys

LIB = os.environ.get("SIFT_LIBRARY") or os.path.expanduser("~/Sift")
MAX_ITEMS = 5
DEBUG = "--debug" in sys.argv

# Words too common to say anything about fit.
STOP = set("""
a an and are as at be by for from has have how i in into is it its of on or that the this to was with you your
app apps code tool tools new use using used make build built get one more all can will just not now via what
about like out over than then up so do does our we they their them via best fast simple small easy guide docs
readme project projects file files data open source free github com www http https org io dev main api cli
""".split())

# Names too generic to prove a repo fits an Item (most saved Items are about Claude Code and agents).
GENERIC = set("""
claude code claude-code agent agents ai llm llms gpt model models sdk core client server web app apps api types
node utils util lib test tests testing plugin plugins skill skills mcp prompt prompts tool tools kit cli ui
config common shared base starter template demo example
""".split())

# File extension → stack words.
EXT_STACK = {
    ".swift": ["swift", "swiftui", "macos", "ios", "xcode"], ".py": ["python"], ".ts": ["typescript", "javascript", "node"],
    ".tsx": ["react", "typescript"], ".jsx": ["react", "javascript"], ".js": ["javascript", "node"], ".go": ["go", "golang"],
    ".rs": ["rust"], ".rb": ["ruby", "rails"], ".kt": ["kotlin", "android"], ".dart": ["dart", "flutter"],
    ".java": ["java"], ".php": ["php", "laravel"], ".vue": ["vue"], ".svelte": ["svelte"], ".sql": ["sql", "postgres"],
}


def words(text):
    return [w for w in re.findall(r"[a-z][a-z0-9+#.-]{1,30}", text.lower()) if w not in STOP and len(w) > 2]


def frontmatter(path):
    try:
        text = open(path, encoding="utf-8", errors="replace").read()
    except OSError:
        return None
    if not text.startswith("---"):
        return None
    end = text.find("\n---", 3)
    if end < 0:
        return None
    meta = {}
    for line in text[3:end].splitlines():
        if ":" not in line:
            continue
        k, v = line.split(":", 1)
        v = v.strip()
        try:
            meta[k.strip()] = json.loads(v) if v[:1] in '"[' else v
        except ValueError:
            meta[k.strip()] = v.strip('"')
    return meta


def expiring_intents():
    """Ids of the user's Intents whose Items expire (`left: expire <days>`); `know` in a library made before Intent files."""
    folder = os.path.join(LIB, "intents")
    if not os.path.isdir(folder):
        return {"know"}
    found = set()
    for name in os.listdir(folder):
        meta = frontmatter(os.path.join(folder, name)) if name.endswith(".md") else None
        if meta and str(meta.get("left", "")).startswith("expire"):
            found.add(name[:-3])
    return found


def repo_profile(cwd):
    """Strong terms (names, dependencies) and stack terms (languages, frameworks, README topics)."""
    try:
        root = subprocess.run(["git", "-C", cwd, "rev-parse", "--show-toplevel"], capture_output=True, text=True,
                              timeout=3).stdout.strip() or cwd
    except Exception:
        root = cwd
    strong, stack = set(), set()
    name = os.path.basename(root.rstrip("/")).lower()
    strong.add(name)
    strong.update(p for p in re.split(r"[-_. ]", name) if len(p) > 3)

    def read(rel, limit=20000):
        try:
            return open(os.path.join(root, rel), encoding="utf-8", errors="ignore").read(limit)
        except OSError:
            return ""

    pkg = read("package.json")
    if pkg:
        try:
            j = json.loads(pkg)
            for key in ("dependencies", "devDependencies"):
                for dep in (j.get(key) or {}):
                    dep = dep.lower()
                    # "@prisma/client" says prisma; "@types/node" says nothing.
                    strong.add(dep[1:].split("/")[0] if dep.startswith("@") else dep)
        except ValueError:
            pass
    for m in re.finditer(r'url:\s*"https://github\.com/[^/]+/([^"/.]+)', read("Package.swift")):
        strong.add(m.group(1).lower())
    for m in re.finditer(r'^\s*"?([A-Za-z0-9_.-]+)\s*[=<>~!]', read("requirements.txt"), re.M):
        strong.add(m.group(1).lower())
    for m in re.finditer(r'^\s*"([A-Za-z0-9_.-]+)', read("pyproject.toml"), re.M):
        strong.add(m.group(1).lower())

    # Languages from tracked files.
    try:
        files = subprocess.run(["git", "-C", root, "ls-files"], capture_output=True, text=True, timeout=3).stdout.split()
    except Exception:
        files = []
    for f in files[:5000]:
        stack.update(EXT_STACK.get(os.path.splitext(f)[1], []))

    readme = read("README.md", 4000) + read("CLAUDE.md", 4000)
    counts = {}
    for w in words(readme):
        counts[w] = counts.get(w, 0) + 1
    stack.update(w for w, c in counts.items() if c >= 5)
    strong -= STOP | GENERIC
    stack -= GENERIC
    return root, strong, stack


def same_project(item, root, remote):
    """The user tied this Item to this repo: its folder holds the repo, or it names the repo's GitHub remote."""
    p = str(item.get("project") or "")
    if not p:
        return False
    if p[0] in "~/":
        folder, here = os.path.realpath(os.path.expanduser(p)), os.path.realpath(root)
        return here == folder or here.startswith(folder + os.sep)
    return p.lower() == remote


def github_remote(root):
    """`owner/repo` of origin in lowercase, or an empty string."""
    try:
        url = subprocess.run(["git", "-C", root, "remote", "get-url", "origin"], capture_output=True, text=True, timeout=3).stdout
    except Exception:
        return ""
    m = re.search(r"github\.com[:/]([^/\s]+/[^/\s]+?)(?:\.git)?/?\s*$", url)
    return m.group(1).lower() if m else ""


def score(item, strong, stack):
    """Strong hits (repo/dependency names in the Item's tags, title or URL) count 3; stack hits in tags count 1."""
    tags = {t.lower() for t in (item.get("tags") or []) if isinstance(t, str)}
    title_words = set(words(str(item.get("title", ""))))
    url = str(item.get("url", "")).lower()
    url_words = set(re.split(r"[/._-]", url))
    hits = set()
    s = 0
    for term in strong:
        if len(term) >= 4 and (term in tags or term in title_words or term in url_words):
            s += 3
            hits.add(term)
    for term in stack:
        if term in tags:
            s += 1
            hits.add(term)
    return s, hits


def main():
    try:
        event = json.load(sys.stdin)
    except ValueError:
        event = {}
    cwd = event.get("cwd") or os.getcwd()
    items_dir = os.path.join(LIB, "items")
    if not os.path.isdir(items_dir):
        return
    root, strong, stack = repo_profile(cwd)
    if os.path.realpath(root) == os.path.realpath(LIB):
        return  # inside the library itself

    seen_path = os.path.join(LIB, ".sift", "hook-seen.json")
    today = datetime.date.today().isoformat()
    try:
        seen = json.load(open(seen_path))
    except (OSError, ValueError):
        seen = {}
    if seen.get(root) == today and not DEBUG:
        return

    found = []
    news = expiring_intents()
    remote = github_remote(root)
    for name in os.listdir(items_dir):
        if not name.endswith(".md"):
            continue
        meta = frontmatter(os.path.join(items_dir, name))
        # Untried only: "sorted" is the file's word for it.
        if not meta or meta.get("status") not in ("sorted", "triage"):
            continue
        if same_project(meta, root, remote):
            found.append((100, name[:-3], meta, {"project"}))
            continue
        # News expires on its own (an Intent with `left: expire`): never worth a session's attention.
        if meta.get("intent") in news:
            continue
        s, hits = score(meta, strong, stack)
        # "Clearly matching": a name hit, or at least two distinct stack hits.
        if s >= 3 or len(hits) >= 2:
            found.append((s, name[:-3], meta, hits))
    if DEBUG:
        print(f"repo={root}\nstrong={sorted(strong)}\nstack={sorted(stack)}", file=sys.stderr)
    if not found:
        return
    found.sort(key=lambda f: (-f[0], f[1]))
    top = found[:MAX_ITEMS]

    os.makedirs(os.path.dirname(seen_path), exist_ok=True)
    seen[root] = today
    try:
        json.dump(seen, open(seen_path, "w"), indent=1)
    except OSError:
        pass

    lines = []
    for s, id_, meta, hits in top:
        why = meta.get("next") or meta.get("why") or ""
        lines.append(f"- [{meta.get('intent')}] {meta.get('title')}: {why} ({LIB}/items/{id_}.md)")
    count = len(top)
    user = f"Sift: {count} saved {'Item fits' if count == 1 else 'Items fit'} this repo\n" + "\n".join(
        f"  [{m.get('intent')}] {m.get('title')}" for _, _, m, _ in top)
    context = (f"The user saved these Items in Sift that match this repo (matched on: "
               f"{', '.join(sorted(set().union(*(h for *_, h in top))))}). Mention them only when relevant; "
               f"any install command must be shown and confirmed first.\n" + "\n".join(lines))
    print(json.dumps({
        "systemMessage": user,
        "hookSpecificOutput": {"hookEventName": "SessionStart", "additionalContext": context},
    }))


if __name__ == "__main__":
    try:
        main()
    except Exception as e:  # never break a session start
        if DEBUG:
            raise
        print(f"sift hook: {e}", file=sys.stderr)
