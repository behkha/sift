# Chat runs on Claude Code, with Sift's own tools and Sift's own transcript

The built-in chat (2026-12-17) runs one long-lived `claude -p` with streaming input and output per open conversation, on the user's subscription (ADR 0001). It gets the app's own `sift-mcp` (ADR 0004) plus web fetch and search, and no shell or file tools. Conversations are markdown in `~/Sift/chats/` (ADR 0002); a new process is given the transcript.

## Considered Options
- One `claude -p --resume` per turn, as other GUIs do: simpler, but a second slower per turn, and the history lives in the account's folder, which Sift lets the user switch.
- The Anthropic API: needs a key and money per use (ADR 0001).

## Consequences
Chat cannot use Claude Code's safe mode, which drops the tool server; `--setting-sources ""` and `--strict-mcp-config` keep the user's own CLAUDE.md, plugins and hooks out instead. Item text and web pages are untrusted and Claude can change Items, so every change shows with Undo and nothing Claude does in chat can run a command.
