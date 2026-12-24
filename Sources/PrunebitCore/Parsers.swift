import Foundation

struct WorktreeEntry: Equatable {
    var path = "", head = "", branch: String?, locked = false, prunable = false, bare = false
}

struct StatusSummary: Equatable {
    var changed = 0
    var ignored: [String] = [] // relative paths, folders end in "/"
}

enum Parsers {
    /// `git worktree list --porcelain -z`: the first entry is the main folder.
    static func worktrees(_ text: String) -> [WorktreeEntry] {
        var result: [WorktreeEntry] = []
        for field in text.split(separator: "\0", omittingEmptySubsequences: true) {
            let parts = field.split(separator: " ", maxSplits: 1).map(String.init)
            let value = parts.count > 1 ? parts[1] : ""
            if parts[0] == "worktree" { result.append(WorktreeEntry(path: value)); continue }
            guard !result.isEmpty else { continue }
            let i = result.count - 1
            switch parts[0] {
            case "HEAD": result[i].head = value
            case "branch": result[i].branch = value.replacingOccurrences(of: "refs/heads/", with: "")
            case "locked": result[i].locked = true
            case "prunable": result[i].prunable = true
            case "bare": result[i].bare = true
            default: break
            }
        }
        return result
    }

    /// `git status --porcelain=v1 -z --ignored`
    static func status(_ text: String) -> StatusSummary {
        var summary = StatusSummary()
        var fields = text.split(separator: "\0", omittingEmptySubsequences: true).makeIterator()
        while let field = fields.next() {
            let code = field.prefix(2)
            if code == "!!" { summary.ignored.append(String(field.dropFirst(3))); continue }
            summary.changed += 1
            if code.contains("R") || code.contains("C") { _ = fields.next() } // the old name follows
        }
        return summary
    }

    /// `lsof -d cwd -Fpcn` → working folder and program name.
    static func workingFolders(_ text: String) -> [(command: String, path: String)] {
        var command = "", result: [(command: String, path: String)] = []
        for line in text.split(separator: "\n") {
            switch line.first {
            case "c": command = String(line.dropFirst())
            case "n": result.append((command, String(line.dropFirst())))
            default: break
            }
        }
        return result
    }
}

/// Which ignored files come back with an install or a build.
enum Rebuildable {
    enum Kind { case modules, build }

    static func kind(_ relativePath: String) -> Kind? {
        let name = (relativePath as NSString).lastPathComponent
        if ["node_modules", ".venv", "venv", "Pods", ".pnpm-store"].contains(name) { return .modules }
        if [".next", ".nuxt", ".output", ".turbo", ".svelte-kit", ".astro", ".parcel-cache", ".vite", ".cache",
            "dist", "build", "out", "target", ".build", "coverage", "__pycache__", ".pytest_cache", ".swc",
            "test-results", "__screenshots__", "playwright-report", ".open-next", "DerivedData",
            ".DS_Store", "next-env.d.ts", ".eslintcache"].contains(name) { return .build }
        if name.hasSuffix(".tsbuildinfo") || name.hasSuffix(".log") || name.hasSuffix(".pyc") { return .build }
        return nil
    }
}
