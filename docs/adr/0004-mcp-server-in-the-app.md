# Claude Code works with Sift through an MCP server built from the app's own code

The user wants to ask Claude Code in plain words to save a link or Idea, find what they saved, set an Item's Intent, mark it Done, show Triage and open an Item in the app. The plugin ships a stdio MCP server, `sift-mcp`, built from `SiftCore` and installed inside `Sift.app`; the plugin's `.mcp.json` starts it through a small launcher. It writes Items with the app's own Capture, Frontmatter and Triage code and commits each change to git, so the app picks changes up via FSEvents and sorts new Items itself. Claude Code starts the process per session and ends it with the session, so ADR 0001 holds; the files stay the store (ADR 0002).

The server offers a few Sift tools (save, find, get, set Intent, Done, drop, Triage, open), not generic file tools, and speaks newline-delimited JSON-RPC by hand rather than through the official Swift SDK, which pulls in NIO, Crypto and Yams for five methods.

## Considered Options
- More plugin skills, no server: skills can already edit `~/Sift`, but Claude hand-writes frontmatter (format drift), cannot fetch link titles, and each action costs several edits and permission prompts.
- Python server in the plugin: works without the app, but is a third copy of the frontmatter codec (after `match.py` and the Triage skill) and has no fetch.
- Generic vault servers (mcpvault, obsidian-mcp, basic-memory): file CRUD or their own index, none know Intent, Triage or Done.

## Consequences
The MCP tools need `Sift.app` installed; the launcher says so when it is missing. The author also asked for skills (2026-12-15): the `library` skill maps plain requests to the tools and, without them, teaches the `sift://` URLs and the app's exact file format. `/sift:triage` uses the tools when present.
