import Foundation

public struct ShellResult: Sendable {
    public let status: Int32
    public let output: String
    public var ok: Bool { status == 0 }
    public var trimmed: String { output.trimmingCharacters(in: .whitespacesAndNewlines) }
}

/// Runs a command without a shell. Blocking: call off the main thread.
enum Shell {
    static func run(_ path: String, _ arguments: [String], cwd: String? = nil,
                    mergeStderr: Bool = false, timeout: TimeInterval? = nil) -> ShellResult {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        if let cwd { process.currentDirectoryURL = URL(fileURLWithPath: cwd) }
        var env = ProcessInfo.processInfo.environment
        // An inherited GIT_DIR or GIT_WORK_TREE would point every check at the wrong repo.
        for key in env.keys where key.hasPrefix("GIT_") { env[key] = nil }
        env["LC_ALL"] = "C"
        env["GIT_OPTIONAL_LOCKS"] = "0" // `git status` must not rewrite the index while we only look
        env["GIT_TERMINAL_PROMPT"] = "0"
        env["GH_PROMPT_DISABLED"] = "1"
        process.environment = env
        let out = Pipe()
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = out
        process.standardError = mergeStderr ? out : FileHandle.nullDevice
        do { try process.run() } catch { return ShellResult(status: -1, output: error.localizedDescription) }
        if let timeout {
            let pid = process.processIdentifier
            let watchdog = DispatchWorkItem { kill(pid, SIGTERM) }
            DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: watchdog)
            defer { watchdog.cancel() }
            return finish(process, out)
        }
        return finish(process, out)
    }

    private static func finish(_ process: Process, _ out: Pipe) -> ShellResult {
        let data = out.fileHandleForReading.readDataToEndOfFile() // read before wait: avoids a full-pipe deadlock
        process.waitUntilExit()
        let status = process.terminationReason == .exit ? process.terminationStatus : -1
        return ShellResult(status: status, output: String(decoding: data, as: UTF8.self))
    }
}

enum Git {
    static func run(_ dir: String, _ arguments: [String], mergeStderr: Bool = false) -> ShellResult {
        Shell.run("/usr/bin/git", ["-C", dir, "-c", "core.fsmonitor=false"] + arguments, mergeStderr: mergeStderr)
    }
}
