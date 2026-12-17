import Foundation

/// The sorting prompt and its output schema.
enum SortPrompt {
    static func make(_ items: [Item], own: [Item], stories: [Story] = [], settings: SiftSettings) -> String {
        var p = """
        You sort Items for \(settings.who)'s personal inbox, Sift: posts, articles, GitHub repos, prompts and skills they \
        saved, plus their own Problems (small everyday annoyances) and Ideas.
        \(settings.aboutPrompt)
        Give every Item exactly one Intent:
        - read: worth reading in full later (long-form, deep explanations). Done = read and summarised.
        - try: a tool, skill, prompt, repo or technique to try or install soon. Done = tried or installed.
        - build: something to build or a Problem/Idea worth a project. Done = turned into a project or dropped.
        - know: news worth knowing this week; it expires on its own after 30 days. Most news posts are know.
        - reference: docs or resources to look up when needed. Never done.

        For each Item return:
        - id (unchanged), title (short, specific, no site name or emoji; keep their own words for Problems/Ideas)
        - kind: post, article, repo, video, prompt, skill, docs, problem, idea or link
        - intent, confidence (0-1; below 0.7 means they will confirm it in Triage), alt (second-best Intent)
        - why: one sentence on why it matters to \(settings.who), in plain words
        - summary: 1-3 sentences on what it is, concrete, no hype
        - next: the next concrete step, one sentence
        - command: for try Items that install with one shell command (e.g. `npx skills@latest add owner/repo -g \
        --skill=name`, `brew install x`), that command; else empty. Never invent a package name.
        - scope_guard: for build Items only, the smallest version worth shipping in a weekend and what to cut; else empty
        - tags: 1-4 lowercase topic tags
        - related: ids from "Open Problems and Ideas" below that this Item clearly helps with; else empty
        - story: for know Items only, the news event it is about. If it is the same event as one in \
        "Recent Stories", return that Story's id exactly; else a short neutral event title (e.g. "X API moves \
        to pay per use"). Empty for other Intents.

        The fields are saved as they are: no greeting, and don't address them by name.

        Be honest about uncertainty: if two Intents fit, lower the confidence.

        """
        if !own.isEmpty {
            p += "\nOpen Problems and Ideas:\n"
            for o in own.prefix(40) { p += "- \(o.id) [\(o.kind.rawValue)] \(o.title)\n" }
        }
        if !stories.isEmpty {
            p += "\nRecent Stories:\n"
            for s in stories.prefix(60) { p += "- \(s.id): \(s.title)\n" }
        }
        p += "\nItems to sort:\n"
        for i in items {
            p += "\n<item id=\"\(i.id)\">\nkind: \(i.kind.rawValue)\nsource: \(i.source.rawValue)\n"
            p += "title: \(i.title)\n"
            if let u = i.url { p += "url: \(u)\n" }
            if let pr = i.project { p += "project: \(pr.id)\n" }
            if let a = i.author { p += "author: \(a)\n" }
            let body = i.body.trimmingCharacters(in: .whitespacesAndNewlines)
            if !body.isEmpty { p += "text:\n\(body.prefix(3500))\n" }
            p += "</item>\n"
        }
        return p
    }

    static let schema = """
    {"type":"object","properties":{"items":{"type":"array","items":{"type":"object","properties":{
    "id":{"type":"string"},"title":{"type":"string"},
    "kind":{"type":"string","enum":["post","article","repo","video","prompt","skill","docs","problem","idea","link"]},
    "intent":{"type":"string","enum":["read","try","build","know","reference"]},
    "confidence":{"type":"number"},
    "alt":{"type":"string","enum":["read","try","build","know","reference"]},
    "why":{"type":"string"},"summary":{"type":"string"},"next":{"type":"string"},
    "command":{"type":"string"},"scope_guard":{"type":"string"},
    "tags":{"type":"array","items":{"type":"string"}},
    "related":{"type":"array","items":{"type":"string"}},"story":{"type":"string"}},
    "required":["id","title","kind","intent","confidence","alt","why","summary","next","command","scope_guard","tags","related","story"]}}},
    "required":["items"]}
    """.replacingOccurrences(of: "\n", with: "")
}
