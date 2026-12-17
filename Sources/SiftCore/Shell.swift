import Foundation

public struct ShellResult: Sendable {
    public var status: Int32
    public var stdout: String
    public var stderr: String
}

public enum Shell {
    /// A child that exits early must not kill the app with SIGPIPE when we write its stdin.
    private static let ignoreSigpipe: Void = { signal(SIGPIPE, SIG_IGN) }()
    /// Touch before writing to any child's stdin.
    public static var ignoringSigpipe: Void { ignoreSigpipe }

    /// Runs a program with arguments (no shell), optional stdin, in `cwd`, with `env` added.
    /// Apps launched from Finder get a bare PATH, so the user's usual bins are added.
    @discardableResult
    public static func run(_ exe: String, _ args: [String], cwd: URL? = nil, stdin: String? = nil,
                           env extra: [String: String] = [:], timeout: TimeInterval = 600) -> ShellResult {
        _ = ignoreSigpipe
        let p = Process()
        p.executableURL = URL(fileURLWithPath: exe)
        p.arguments = args
        if let cwd { p.currentDirectoryURL = cwd }
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = searchPath.joined(separator: ":")
        // Never inherit a parent Claude Code session's wiring.
        for key in env.keys where key.hasPrefix("CLAUDE_CODE_") || key == "CLAUDECODE" || key == "CLAUDE_CONFIG_DIR" {
            env[key] = nil
        }
        env.merge(extra) { $1 }
        p.environment = env
        let out = Pipe(), err = Pipe(), inp = Pipe()
        p.standardOutput = out
        p.standardError = err
        p.standardInput = inp
        var outData = Data(), errData = Data()
        let group = DispatchGroup()
        group.enter(); group.enter()
        DispatchQueue.global().async { outData = out.fileHandleForReading.readDataToEndOfFile(); group.leave() }
        DispatchQueue.global().async { errData = err.fileHandleForReading.readDataToEndOfFile(); group.leave() }
        do { try p.run() } catch {
            return ShellResult(status: -1, stdout: "", stderr: error.localizedDescription)
        }
        // Arm the timeout first, then feed stdin off this thread so a stalled child can never block us.
        let deadline = DispatchTime.now() + timeout
        DispatchQueue.global().asyncAfter(deadline: deadline) { if p.isRunning { p.terminate() } }
        let writer = inp.fileHandleForWriting
        DispatchQueue.global().async {
            if let stdin { try? writer.write(contentsOf: Data(stdin.utf8)) }
            try? writer.close()
        }
        p.waitUntilExit()
        group.wait()
        return ShellResult(status: p.terminationStatus,
                           stdout: String(decoding: outData, as: UTF8.self),
                           stderr: String(decoding: errData, as: UTF8.self))
    }

    public static var searchPath: [String] {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return ["\(home)/.local/bin", "\(home)/.claude/local", "/opt/homebrew/bin", "/usr/local/bin",
                "/usr/bin", "/bin", "/usr/sbin", "/sbin"]
    }

    public static func which(_ name: String) -> String? {
        for dir in searchPath {
            let path = "\(dir)/\(name)"
            if FileManager.default.isExecutableFile(atPath: path) { return path }
        }
        return nil
    }
}
