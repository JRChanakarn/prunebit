import Foundation

struct DefaultRef: Sendable { let full: String, short: String, branch: String }

/// Read-only: never fetches, never writes. Every call blocks, so use it off the main thread.
public enum Scanner {
    /// Common places for code, limited to the ones that exist.
    public static func defaultRoots(home: String = NSHomeDirectory()) -> [String] {
        ["Documents/GitHub", "Developer", "Projects", "Code", "code", "src", "dev", "repos", "GitHub"]
            .map { home + "/" + $0 }.map(realPath)
            .filter(isFolder)
            .reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
    }

    public static func scan(roots: [String], progress: @escaping @Sendable (Int, Int) -> Void = { _, _ in }) -> [Worktree] {
        var jobs: [(repo: String, entry: WorktreeEntry, all: [String], defaults: [DefaultRef])] = []
        for repo in repos(in: roots) {
            let entries = list(repo) ?? []
            let paths = entries.map { realPath($0.path) }
            let present = entries.dropFirst().filter { !$0.prunable && !$0.bare && isFolder($0.path) }
            guard !present.isEmpty else { continue }
            let defaults = defaultRefs(repo)
            jobs += present.map { (repo, $0, paths, defaults) }
        }
        let folders = workingFolders()
        let total = jobs.count
        progress(0, total)
        let box = Box<Worktree>()
        let work = jobs
        onOwnThreads(count: work.count, width: 8) { i in
            let job = work[i]
            let tree = inspect(repo: job.repo, entry: job.entry, siblings: job.all, folders: folders,
                               defaults: job.defaults, measuring: true)
            progress(box.append(tree), total)
        }
        return box.items.sorted { ($0.sizes.total, $0.path) > ($1.sizes.total, $1.path) }
    }

    /// Main folders of every repo under the roots, found through repos or through their worktrees.
    static func repos(in roots: [String], depth: Int = 3) -> [String] {
        var found: Set<String> = []
        func visit(_ dir: String, _ left: Int) {
            if FileManager.default.fileExists(atPath: dir + "/.git") {
                if let first = list(dir)?.first { found.insert(realPath(first.path)) }
                return
            }
            guard left > 0, let names = try? FileManager.default.contentsOfDirectory(atPath: dir) else { return }
            for name in names where !name.hasPrefix(".") && name != "node_modules" && name != "Library" {
                let path = dir + "/" + name
                if isFolder(path), !isLink(path) { visit(path, left - 1) }
            }
        }
        for root in roots { visit(realPath(root), depth) }
        return found.sorted()
    }

    static func list(_ dir: String) -> [WorktreeEntry]? {
        let result = Git.run(dir, ["worktree", "list", "--porcelain", "-z"])
        return result.ok ? Parsers.worktrees(result.output) : nil
    }

    /// nil when lsof told us nothing. That must block removal, not allow it.
    static func workingFolders() -> [(command: String, path: String)]? {
        let result = Shell.run("/usr/sbin/lsof", ["-w", "-a", "-u", String(getuid()), "-d", "cwd", "-Fpcn", "+c", "0"])
        let folders = Parsers.workingFolders(result.output)
        return folders.isEmpty ? nil : folders
    }

    static func inspect(repo: String, entry: WorktreeEntry, siblings: [String],
                        folders: [(command: String, path: String)]?,
                        defaults: [DefaultRef], measuring: Bool = false) -> Worktree {
        let path = realPath(entry.path)
        var f = Facts()
        var ignored: [String] = []
        func fail(_ what: String) { if f.failedCheck == nil { f.failedCheck = what } }

        f.locked = entry.locked
        f.containsWorktree = siblings.contains { $0 != path && isInside($0, path) }
        if let folders {
            f.processes = Array(Set(folders.filter { isInside($0.path, path) }.map(\.command))).sorted()
        } else { fail("lsof") }

        // Explicit flags: a user's status.showUntrackedFiles=no would hide files from us and from git's own check.
        let status = Git.run(path, ["status", "--porcelain=v1", "-z", "--untracked-files=normal",
                                    "--ignored=traditional", "--ignore-submodules=none"])
        if status.ok {
            let summary = Parsers.status(status.output)
            f.changedFiles = summary.changed
            ignored = summary.ignored
            f.privateFiles = summary.ignored.filter { relative in
                Rebuildable.kind(relative) == nil && !isLink(trimSlash(path + "/" + relative))
                    && !FileManager.default.contentsEqual(atPath: trimSlash(path + "/" + relative),
                                                          andPath: trimSlash(repo + "/" + relative))
            }.sorted()
        } else { fail("git status") }

        let index = Git.run(path, ["ls-files", "-v", "-z"])
        if index.ok {
            f.hiddenFiles = index.output.split(separator: "\0").filter { line in
                guard let tag = line.first else { return false }
                if tag.isLowercase { return true }
                return tag == "S" && FileManager.default.fileExists(atPath: path + "/" + line.dropFirst(2))
            }.count
        } else { fail("git ls-files") }

        let gitDir = Git.run(path, ["rev-parse", "--absolute-git-dir"])
        if gitDir.ok {
            let dir = gitDir.trimmed
            f.operation = ["rebase-merge", "rebase-apply", "MERGE_HEAD", "CHERRY_PICK_HEAD", "REVERT_HEAD", "BISECT_LOG"]
                .contains { FileManager.default.fileExists(atPath: dir + "/" + $0) }
            f.lastTouched = [dir + "/logs/HEAD", dir + "/index", dir + "/HEAD", path].compactMap(modified).max()
        } else { fail("git rev-parse") }

        // Read HEAD ourselves: the listing may be a moment old.
        let head = Git.run(path, ["rev-parse", "HEAD"])
        if !head.ok { fail("git rev-parse HEAD") }
        let sha = head.ok ? head.trimmed : entry.head

        for ref in defaults {
            let check = Git.run(path, ["merge-base", "--is-ancestor", sha, ref.full])
            if check.status == 0 { f.mergedInto = ref.short; break }
            if check.status != 1 { fail("git merge-base") }
        }
        f.isDefaultBranch = entry.branch.map { b in defaults.contains { $0.branch == b } } ?? false
        // A long-lived checkout under another name: it follows the default branch and sits exactly on it.
        if !f.isDefaultBranch, entry.branch != nil {
            let upstream = Git.run(path, ["rev-parse", "--symbolic-full-name", "@{upstream}"])
            if upstream.ok, let ref = defaults.first(where: { $0.full == upstream.trimmed }) {
                f.isDefaultBranch = Git.run(path, ["rev-parse", ref.full]).trimmed == sha
            }
        }

        let unpushed = Git.run(path, ["rev-list", "--count", sha, "--not", "--remotes"])
        if unpushed.ok, let count = Int(unpushed.trimmed) { f.unpushedCommits = count } else { fail("git rev-list") }

        if entry.branch == nil {
            let refs = Git.run(path, ["for-each-ref", "--contains", sha, "--count=1",
                                      "refs/heads", "refs/remotes", "refs/tags"])
            if refs.ok { f.orphanCommits = refs.trimmed.isEmpty } else { fail("git for-each-ref") }
        }

        if let branch = entry.branch, !f.isDefaultBranch {
            let prs = GitHub.pullRequests(repo: repo, branch: branch)
            // Same commit only. A PR that merged before later commits were added doesn't cover those.
            if let exact = prs.first(where: { $0.state == "MERGED" && $0.headRefOid == sha }) {
                f.pullRequest = exact
                f.pullRequestMerged = true
            } else {
                f.pullRequest = prs.first { $0.state == "OPEN" } ?? prs.first
            }
        }

        let log = Git.run(path, ["log", "-1", "--format=%ct%x00%s", sha]).trimmed.split(separator: "\0", maxSplits: 1)
        return Worktree(path: path, repo: repo, branch: entry.branch, head: sha, facts: f,
                        sizes: measuring ? measure(path, ignored: ignored) : Sizes(),
                        commitSubject: log.count > 1 ? String(log[1]) : "",
                        commitDate: log.first.flatMap { Double($0) }.map { Date(timeIntervalSince1970: $0) })
    }

    static func defaultRefs(_ repo: String) -> [DefaultRef] {
        let symbolic = Git.run(repo, ["symbolic-ref", "refs/remotes/origin/HEAD"])
        let names: [String]
        if symbolic.ok { names = [symbolic.trimmed.replacingOccurrences(of: "refs/remotes/origin/", with: "")] }
        else {
            names = ["main", "master"].filter { name in
                ["refs/remotes/origin/", "refs/heads/"].contains { Git.run(repo, ["show-ref", "--verify", "-q", $0 + name]).ok }
            }.prefix(1).map { $0 }
        }
        return names.flatMap { name in
            [DefaultRef(full: "refs/remotes/origin/" + name, short: "origin/" + name, branch: name),
             DefaultRef(full: "refs/heads/" + name, short: name, branch: name)]
        }.filter { Git.run(repo, ["show-ref", "--verify", "-q", $0.full]).ok }
    }

    /// Disk use in one pass, counting hard links once like `du`, never following symlinks.
    /// Files shared with a pnpm or bun store count here but may not come back.
    static func measure(_ path: String, ignored: [String]) -> Sizes {
        var kinds: [String: Rebuildable.Kind] = [:]
        for relative in ignored { kinds[trimSlash(path + "/" + relative)] = Rebuildable.kind(relative) }
        var sizes = Sizes(), seen: Set<UInt64> = []
        var current: (kind: Rebuildable.Kind, level: Int16)?
        guard let root = strdup(path) else { return sizes }
        defer { free(root) }
        var argv: [UnsafeMutablePointer<CChar>?] = [root, nil]
        guard let walk = fts_open(&argv, FTS_PHYSICAL | FTS_NOCHDIR | FTS_XDEV, nil) else { return sizes }
        defer { fts_close(walk) }
        while let item = fts_read(walk) {
            let info = Int32(item.pointee.fts_info), level = item.pointee.fts_level
            if info == FTS_DP {
                if current?.level == level { current = nil }
                continue
            }
            guard info != FTS_DNR, info != FTS_ERR, info != FTS_NS, let stat = item.pointee.fts_statp else { continue }
            var kind = current?.kind
            if current == nil, !kinds.isEmpty, let found = kinds[String(cString: item.pointee.fts_path)] {
                kind = found
                if info == FTS_D { current = (found, level) }
            }
            if info != FTS_D, stat.pointee.st_nlink > 1, !seen.insert(stat.pointee.st_ino).inserted { continue }
            let bytes = Int64(stat.pointee.st_blocks) * 512
            sizes.total += bytes
            switch kind {
            case .modules: sizes.modules += bytes
            case .build: sizes.build += bytes
            case nil: break
            }
        }
        return sizes
    }

    public static func freeSpace() -> Int64 {
        let values = try? URL(fileURLWithPath: NSHomeDirectory()).resourceValues(forKeys: [.volumeAvailableCapacityKey])
        return Int64(values?.volumeAvailableCapacity ?? 0)
    }
}

/// Pull requests through the user's own `gh`. Without it we just know less, which only makes us more careful.
enum GitHub {
    static let gh = ["/opt/homebrew/bin/gh", "/usr/local/bin/gh"]
        .first { FileManager.default.isExecutableFile(atPath: $0) }

    static func pullRequests(repo: String, branch: String) -> [PullRequest] {
        guard let gh, Git.run(repo, ["remote", "get-url", "origin"]).output.contains("github.com") else { return [] }
        let result = Shell.run(gh, ["pr", "list", "--head", branch, "--state", "all", "--limit", "10",
                                    "--json", "number,title,state,headRefOid,url"], cwd: repo, timeout: 20)
        guard result.ok else { return [] }
        return (try? JSONDecoder().decode([PullRequest].self, from: Data(result.output.utf8))) ?? []
    }
}

final class Box<T: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [T] = []
    @discardableResult func append(_ value: T) -> Int { lock.withLock { values.append(value); return values.count } }
    var items: [T] { lock.withLock { values } }
}

/// Runs blocking work side by side on threads of its own. The shared pools (GCD, Swift tasks) can fill up
/// with callers waiting for this very work, and then nothing moves.
func onOwnThreads(count: Int, width: Int, _ body: @escaping @Sendable (Int) -> Void) {
    let next = Box<Int>(), finished = DispatchSemaphore(value: 0)
    let threads = min(count, width)
    for _ in 0..<threads {
        let thread = Thread {
            while true {
                let i = next.append(0) - 1
                if i >= count { break }
                body(i)
            }
            finished.signal()
        }
        thread.stackSize = 2 << 20
        thread.qualityOfService = .userInitiated
        thread.start()
    }
    for _ in 0..<threads { finished.wait() }
}

func realPath(_ path: String) -> String {
    guard let resolved = realpath(path, nil) else { return path }
    defer { free(resolved) }
    return String(cString: resolved)
}
func isInside(_ path: String, _ folder: String) -> Bool { path == folder || path.hasPrefix(folder + "/") }
func trimSlash(_ path: String) -> String { path.hasSuffix("/") ? String(path.dropLast()) : path }
func isFolder(_ path: String) -> Bool {
    var folder: ObjCBool = false
    return FileManager.default.fileExists(atPath: path, isDirectory: &folder) && folder.boolValue
}
func isLink(_ path: String) -> Bool { (try? FileManager.default.destinationOfSymbolicLink(atPath: path)) != nil }
func modified(_ path: String) -> Date? {
    (try? FileManager.default.attributesOfItem(atPath: path))?[.modificationDate] as? Date
}
