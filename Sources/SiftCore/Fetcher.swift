import Foundation

/// What a shared link turned out to be, before sorting.
public struct Fetched: Sendable {
    public var title: String
    public var kind: Kind
    public var source: Source
    public var author: String?
    public var text: String
    public var url: String
}

/// Reads what was shared, free and without logins: X posts via api.fxtwitter.com,
/// GitHub repos via their README, everything else as a web page.
public enum Fetcher {
    public static func fetch(_ raw: String) async -> Fetched {
        let urlString = normalize(raw)
        guard let url = URL(string: urlString), let host = url.host()?.lowercased() else {
            return Fetched(title: raw, kind: .link, source: .web, text: "", url: raw)
        }
        if host.hasSuffix("x.com") || host.hasSuffix("twitter.com") {
            if let f = await fetchX(url) { return f }
            // Deleted, private or unreachable: keep a readable title; X pages need JS, so the web path is useless.
            let user = url.pathComponents.dropFirst().first ?? "x"
            return Fetched(title: "Post by @\(user)", kind: .post, source: .x, author: "@\(user)", text: "", url: urlString)
        }
        if host == "github.com", let f = await fetchGitHub(url) { return f }
        return await fetchWeb(url)
    }

    public static func normalize(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if !s.contains("://") { s = "https://" + s }
        return s
    }

    // MARK: X

    static func fetchX(_ url: URL) async -> Fetched? {
        let parts = url.pathComponents.filter { $0 != "/" }
        guard let i = parts.firstIndex(of: "status"), i > 0, i + 1 < parts.count else { return nil }
        let user = parts[i - 1], id = parts[i + 1]
        guard let api = URL(string: "https://api.fxtwitter.com/\(user)/status/\(id)"),
              let json = await getJSON(api) as? [String: Any],
              let tweet = json["tweet"] as? [String: Any] else { return nil }
        let text = (tweet["text"] as? String) ?? ""
        let author = tweet["author"] as? [String: Any]
        let handle = (author?["screen_name"] as? String).map { "@\($0)" } ?? "@\(user)"
        var body = text
        if let quote = tweet["quote"] as? [String: Any], let qt = quote["text"] as? String {
            let qa = ((quote["author"] as? [String: Any])?["screen_name"] as? String) ?? ""
            body += "\n\n> Quoting @\(qa): \(qt)"
        }
        if let article = tweet["article"] as? [String: Any] {
            if let t = article["title"] as? String { body = "# \(t)\n\n" + body }
            if let p = article["preview_text"] as? String { body += "\n\n\(p)" }
        }
        let links = linkList(in: tweet)
        if !links.isEmpty { body += "\n\nLinks: " + links.joined(separator: " ") }
        return Fetched(title: firstLine(text, max: 90), kind: .post, source: .x, author: handle,
                       text: body, url: url.absoluteString)
    }

    static func linkList(in tweet: [String: Any]) -> [String] {
        guard let raw = tweet["raw_text"] as? [String: Any],
              let facets = raw["facets"] as? [[String: Any]] else { return [] }
        return facets.compactMap { $0["replacement"] as? String }.filter { $0.hasPrefix("http") }
    }

    // MARK: GitHub

    static func fetchGitHub(_ url: URL) async -> Fetched? {
        let parts = url.pathComponents.filter { $0 != "/" }
        guard parts.count >= 2 else { return nil }
        let owner = parts[0], repo = parts[1]
        let meta = await getJSON(URL(string: "https://api.github.com/repos/\(owner)/\(repo)")!) as? [String: Any]
        var req = URLRequest(url: URL(string: "https://api.github.com/repos/\(owner)/\(repo)/readme")!)
        req.setValue("application/vnd.github.raw", forHTTPHeaderField: "Accept")
        req.setValue("Sift", forHTTPHeaderField: "User-Agent")
        let readme = (try? await URLSession.shared.data(for: req)).map { String(decoding: $0.0, as: UTF8.self) } ?? ""
        let desc = (meta?["description"] as? String) ?? ""
        let stars = meta?["stargazers_count"] as? Int
        var body = desc.isEmpty ? "" : "\(desc)\n\n"
        if let stars { body += "Stars: \(stars)\n\n" }
        body += String(readme.prefix(20_000))
        let isSkill = readme.localizedCaseInsensitiveContains("SKILL.md") || repo.lowercased().contains("skill")
        return Fetched(title: repo, kind: isSkill ? .skill : .repo, source: .github, author: owner,
                       text: body, url: url.absoluteString)
    }

    // MARK: Web

    static func fetchWeb(_ url: URL) async -> Fetched {
        var req = URLRequest(url: url, timeoutInterval: 20)
        req.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 15_0) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15",
                     forHTTPHeaderField: "User-Agent")
        let host = url.host()?.replacingOccurrences(of: "www.", with: "") ?? url.absoluteString
        guard let (data, _) = try? await URLSession.shared.data(for: req) else {
            // Unreachable: "one-shot-python-tools" → "One shot python tools", else the host.
            let last = url.pathComponents.last(where: { $0 != "/" && !$0.allSatisfy(\.isNumber) })?
                .replacingOccurrences(of: "-", with: " ").replacingOccurrences(of: "_", with: " ")
                .replacingOccurrences(of: ".html", with: "")
            let title = last.map { $0.prefix(1).uppercased() + $0.dropFirst() } ?? host
            return Fetched(title: title, kind: .article, source: .web, text: "", url: url.absoluteString)
        }
        let html = String(decoding: data, as: UTF8.self)
        let title = meta(html, property: "og:title") ?? tag(html, "title") ?? host
        let desc = meta(html, property: "og:description") ?? meta(html, name: "description") ?? ""
        let text = visibleText(html)
        let isVideo = host.contains("youtube.com") || host.contains("youtu.be") || host.contains("vimeo.com")
        let isDocs = host.hasPrefix("docs.") || host.hasPrefix("developer.") || url.path().contains("/docs")
        return Fetched(title: decodeEntities(title).trimmingCharacters(in: .whitespacesAndNewlines),
                       kind: isVideo ? .video : (isDocs ? .docs : .article), source: .web, author: nil,
                       text: ([decodeEntities(desc)] + [String(text.prefix(20_000))]).filter { !$0.isEmpty }
                           .joined(separator: "\n\n"),
                       url: url.absoluteString)
    }

    static func meta(_ html: String, property: String? = nil, name: String? = nil) -> String? {
        let attr = property.map { "property=[\"']\(NSRegularExpression.escapedPattern(for: $0))[\"']" }
            ?? "name=[\"']\(NSRegularExpression.escapedPattern(for: name!))[\"']"
        let patterns = ["<meta[^>]*\(attr)[^>]*content=[\"']([^\"']*)[\"']",
                        "<meta[^>]*content=[\"']([^\"']*)[\"'][^>]*\(attr)"]
        for p in patterns { if let m = firstMatch(p, in: html) { return m } }
        return nil
    }

    static func tag(_ html: String, _ name: String) -> String? {
        firstMatch("<\(name)[^>]*>([\\s\\S]*?)</\(name)>", in: html)
    }

    static func firstMatch(_ pattern: String, in s: String) -> String? {
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let m = re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)),
              m.numberOfRanges > 1, let r = Range(m.range(at: 1), in: s) else { return nil }
        return String(s[r])
    }

    static func visibleText(_ html: String) -> String {
        var s = html
        for p in ["<script[\\s\\S]*?</script>", "<style[\\s\\S]*?</style>", "<nav[\\s\\S]*?</nav>",
                  "<header[\\s\\S]*?</header>", "<footer[\\s\\S]*?</footer>", "<!--[\\s\\S]*?-->"] {
            s = s.replacingOccurrences(of: p, with: " ", options: [.regularExpression, .caseInsensitive])
        }
        s = s.replacingOccurrences(of: "<(br|/p|/h[1-6]|/li|/div)[^>]*>", with: "\n", options: [.regularExpression, .caseInsensitive])
        s = s.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        s = decodeEntities(s)
        s = s.replacingOccurrences(of: "[ \\t]+", with: " ", options: .regularExpression)
        s = s.replacingOccurrences(of: "\\n\\s*\\n+", with: "\n\n", options: .regularExpression)
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func decodeEntities(_ s: String) -> String {
        var out = s
        for (k, v) in ["&amp;": "&", "&lt;": "<", "&gt;": ">", "&quot;": "\"", "&#39;": "'", "&#x27;": "'",
                       "&nbsp;": " ", "&mdash;": "—", "&ndash;": "–", "&hellip;": "…", "&rsquo;": "’", "&lsquo;": "‘",
                       "&ldquo;": "“", "&rdquo;": "”"] {
            out = out.replacingOccurrences(of: k, with: v)
        }
        return out
    }

    static func getJSON(_ url: URL) async -> Any? {
        var req = URLRequest(url: url, timeoutInterval: 20)
        req.setValue("Sift", forHTTPHeaderField: "User-Agent")
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode ?? 500 < 400 else { return nil }
        return try? JSONSerialization.jsonObject(with: data)
    }

    public static func firstLine(_ s: String, max: Int) -> String {
        let line = s.split(whereSeparator: \.isNewline).first.map(String.init) ?? s
        let clean = line.trimmingCharacters(in: .whitespaces)
        return clean.count > max ? String(clean.prefix(max - 1)).trimmingCharacters(in: .whitespaces) + "…" : clean
    }

    /// Finds the first http(s) URL in free text.
    public static func firstURL(in text: String) -> String? {
        let det = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
        let m = det?.firstMatch(in: text, range: NSRange(text.startIndex..., in: text))
        return m?.url?.absoluteString
    }
}
