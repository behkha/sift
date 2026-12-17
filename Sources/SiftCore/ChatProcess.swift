import Foundation

/// One long-lived `claude -p` with streaming input and output for one open conversation (ADR 0007). Messages go in as
/// stream-json lines; events come out one per line. It ends when told to stop, after 10 idle minutes, and at quit.
public final class ChatProcess: @unchecked Sendable {
    /// What the conversation needs to know, on the main thread.
    public enum Event: Sendable {
        /// A piece of Claude's answer.
        case text(String)
        /// A tool call began (`id`, tool name).
        case toolStart(id: String, name: String)
        /// The tool call's input, once complete.
        case toolInput(id: String, input: [String: String])
        /// What the tool returned.
        case toolResult(id: String, text: String, isError: Bool)
        /// The answer is complete; `failure` when the turn ended in an error.
        case done(failure: Claude.Failure?)
        /// The process ended on its own (not by `stop`), mid-answer or idle.
        case died(Claude.Failure)
    }

    public struct Setup: Sendable {
        public var claude: String
        public var job: Job
        public var configDir: String?
        public var systemPrompt: String
        /// `sift-mcp` inside the app bundle.
        public var mcp: String
        public var library: URL

        public init(claude: String, job: Job, configDir: String?, systemPrompt: String, mcp: String, library: URL) {
            self.claude = claude; self.job = job; self.configDir = configDir; self.systemPrompt = systemPrompt
            self.mcp = mcp; self.library = library
        }
    }

    public static let idleLimit: TimeInterval = 600
    /// Nothing from Claude for this long while answering (only `system` retries): the network is not there.
    public static let stallLimit: TimeInterval = 60

    private let process = Process()
    private let input = Pipe()
    private let output = Pipe()
    private let errors = Pipe()
    private let queue = DispatchQueue(label: "sift.chat")
    private var buffer = Data()
    private var errText = Data()
    private var stopping = false
    private var busy = false
    private var idle: DispatchWorkItem?
    private var stall: DispatchWorkItem?
    private let onEvent: @Sendable (Event) -> Void
    /// Input JSON of each tool call, gathered from its deltas.
    private var toolJSON: [Int: (id: String, json: String)] = [:]

    public var isRunning: Bool { process.isRunning }

    /// Starts the process. `onEvent` is called on the main thread.
    public init(_ setup: Setup, onEvent: @escaping @Sendable (Event) -> Void) throws {
        self.onEvent = onEvent
        let mcpConfig: [String: Any] = ["mcpServers": ["sift": ["type": "stdio", "command": setup.mcp, "args": [String](),
                                                              "env": ["SIFT_LIBRARY": setup.library.path]]]]
        let mcpJSON = String(decoding: try JSONSerialization.data(withJSONObject: mcpConfig, options: [.withoutEscapingSlashes]), as: UTF8.self)
        process.executableURL = URL(fileURLWithPath: setup.claude)
        // Isolation without safe mode (which drops --mcp-config servers): none of the user's own settings, CLAUDE.md,
        // plugins, hooks or slash commands; only Sift's tools, web fetch and search; no shell or file tools.
        process.arguments = ["-p", "--input-format", "stream-json", "--output-format", "stream-json", "--include-partial-messages",
                             "--verbose", "--no-session-persistence", "--model", setup.job.model, "--effort", setup.job.effort,
                             "--setting-sources", "", "--strict-mcp-config", "--disable-slash-commands",
                             "--system-prompt", setup.systemPrompt, "--mcp-config", mcpJSON,
                             "--tools", "WebFetch,WebSearch", "--allowedTools", "mcp__sift,WebFetch,WebSearch",
                             // Opening the app from chat would reach whichever Sift owns sift://; links open in place instead.
                             "--disallowedTools", "mcp__sift__open_in_app", "--permission-prompts", "none"]
        process.currentDirectoryURL = setup.library
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = Shell.searchPath.joined(separator: ":")
        for key in env.keys where key.hasPrefix("CLAUDE_CODE_") || key == "CLAUDECODE" || key == "CLAUDE_CONFIG_DIR" { env[key] = nil }
        if let dir = setup.configDir { env["CLAUDE_CONFIG_DIR"] = dir }
        process.environment = env
        process.standardInput = input
        process.standardOutput = output
        process.standardError = errors
        output.fileHandleForReading.readabilityHandler = { [weak self] h in
            let d = h.availableData
            self?.queue.async { self?.read(d) }
        }
        errors.fileHandleForReading.readabilityHandler = { [weak self] h in
            let d = h.availableData
            self?.queue.async { self?.errText.append(d) }
        }
        process.terminationHandler = { [weak self] _ in self?.queue.async { self?.ended() } }
        _ = Shell.ignoringSigpipe
        try process.run()
        armIdle()
    }

    /// Sends one user message. Text is data: JSON-encoded, never into a shell.
    public func send(_ text: String) {
        queue.async { [self] in
            let msg: [String: Any] = ["type": "user", "message": ["role": "user", "content": text]]
            guard let d = try? JSONSerialization.data(withJSONObject: msg) else { return }
            busy = true
            idle?.cancel()
            armStall()
            try? input.fileHandleForWriting.write(contentsOf: d + Data("\n".utf8))
        }
    }

    /// Ends the process (Stop, Clear, idle, quit). No `died` event follows.
    public func stop() {
        queue.async { [self] in
            stopping = true
            idle?.cancel()
            try? input.fileHandleForWriting.close()
            if process.isRunning { process.terminate() }
        }
    }

    // MARK: Reading

    private func read(_ d: Data) {
        guard !d.isEmpty else { return }
        buffer.append(d)
        // Split on the newline byte before decoding, so a multi-byte letter cut between reads stays whole.
        while let nl = buffer.firstIndex(of: 0x0A) {
            let line = buffer[buffer.startIndex..<nl]
            buffer.removeSubrange(buffer.startIndex...nl)
            guard !line.isEmpty, let obj = try? JSONSerialization.jsonObject(with: Data(line)) as? [String: Any] else { continue }
            // Claude's own output counts as life; `system` events do not (offline it sends api_retry for minutes).
            if busy, ["stream_event", "assistant", "user"].contains(obj["type"] as? String ?? "") { armStall() }
            handle(obj)
        }
    }

    private func emit(_ e: Event) {
        let cb = onEvent
        DispatchQueue.main.async { cb(e) }
    }

    /// Events seen with claude 2.1.330: system, stream_event, assistant, user (tool results), rate_limit_event, result.
    /// Unknown ones are ignored.
    private func handle(_ obj: [String: Any]) {
        switch obj["type"] as? String {
        case "stream_event":
            guard let e = obj["event"] as? [String: Any] else { return }
            let index = e["index"] as? Int ?? 0
            switch e["type"] as? String {
            case "content_block_start":
                let block = e["content_block"] as? [String: Any] ?? [:]
                if block["type"] as? String == "tool_use", let id = block["id"] as? String {
                    toolJSON[index] = (id, "")
                    emit(.toolStart(id: id, name: block["name"] as? String ?? ""))
                }
            case "content_block_delta":
                let delta = e["delta"] as? [String: Any] ?? [:]
                switch delta["type"] as? String {
                case "text_delta": if let t = delta["text"] as? String { emit(.text(t)) }
                case "input_json_delta": if let p = delta["partial_json"] as? String { toolJSON[index]?.json += p }
                default: break
                }
            case "content_block_stop":
                if let t = toolJSON.removeValue(forKey: index) {
                    let obj = (try? JSONSerialization.jsonObject(with: Data(t.json.utf8))) as? [String: Any] ?? [:]
                    emit(.toolInput(id: t.id, input: obj.mapValues { "\($0)" }))
                }
            default: break
            }
        case "user":
            let content = (obj["message"] as? [String: Any])?["content"] as? [[String: Any]] ?? []
            for c in content where c["type"] as? String == "tool_result" {
                guard let id = c["tool_use_id"] as? String else { continue }
                let text: String
                if let s = c["content"] as? String { text = s }
                else { text = ((c["content"] as? [[String: Any]]) ?? []).compactMap { $0["text"] as? String }.joined(separator: "\n") }
                emit(.toolResult(id: id, text: text, isError: c["is_error"] as? Bool ?? false))
            }
        case "result":
            busy = false
            stall?.cancel()
            armIdle()
            let failed = (obj["is_error"] as? Bool) == true || (obj["subtype"] as? String).map { $0 != "success" } ?? false
            let text = (obj["result"] as? String) ?? (obj["subtype"] as? String ?? "")
            emit(.done(failure: failed ? Claude.classify(text + " " + String(decoding: errText, as: UTF8.self)) : nil))
        default: break
        }
    }

    private func ended() {
        idle?.cancel()
        output.fileHandleForReading.readabilityHandler = nil
        errors.fileHandleForReading.readabilityHandler = nil
        guard !stopping else { return }
        let err = String(decoding: errText, as: UTF8.self) + String(decoding: buffer, as: UTF8.self)
        emit(.died(Claude.classify(err.isEmpty ? "Claude stopped (exit \(process.terminationStatus))." : err)))
    }

    /// Offline, Claude Code retries quietly for minutes: say so instead of waiting.
    private func armStall() {
        stall?.cancel()
        let w = DispatchWorkItem { [weak self] in
            guard let self, self.busy, !self.stopping else { return }
            self.busy = false
            self.emit(.done(failure: .failed("Timed out: no answer from Claude. The network may be offline.")))
            self.stop()
        }
        stall = w
        queue.asyncAfter(deadline: .now() + Self.stallLimit, execute: w)
    }

    private func armIdle() {
        idle?.cancel()
        let w = DispatchWorkItem { [weak self] in
            guard let self, !self.busy else { return }
            self.stop()
        }
        idle = w
        queue.asyncAfter(deadline: .now() + Self.idleLimit, execute: w)
    }
}
