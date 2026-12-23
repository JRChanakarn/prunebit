import Foundation

public enum Creator: Hashable, Sendable {
    case claudeCode, claudeSubagent, openBot, codex, cursor, unknown

    /// Only what the folder proves. Anything else is `.unknown`, never a guess.
    public static func from(path: String) -> Creator {
        if path.contains("/.claude/worktrees/agent-") { return .claudeSubagent }
        if path.contains("/.claude/worktrees/") { return .claudeCode }
        if path.contains("/OpenBot/Agents/") { return .openBot }
        if path.contains("/.codex/worktrees/") { return .codex }
        if path.contains("/.cursor/worktrees/") { return .cursor }
        return .unknown
    }

    public var name: String? {
        switch self {
        case .claudeCode: "Claude Code"
        case .claudeSubagent: "Claude Code subagent"
        case .openBot: "OpenBot"
        case .codex: "Codex"
        case .cursor: "Cursor"
        case .unknown: nil
        }
    }
}

public struct PullRequest: Codable, Hashable, Sendable {
    public let number: Int
    public let title: String
    public let state: String // OPEN, CLOSED, MERGED
    public let headRefOid: String
    public let url: String
    public init(number: Int, title: String, state: String, headRefOid: String, url: String) {
        self.number = number; self.title = title; self.state = state; self.headRefOid = headRefOid; self.url = url
    }
}

/// Everything the safety decision depends on, read fresh from disk.
public struct Facts: Hashable, Sendable {
    public var failedCheck: String?          // a check that didn't run: never removable
    public var locked = false
    public var operation = false             // rebase, merge, cherry-pick, bisect under way
    public var containsWorktree = false      // another worktree lives inside this folder
    public var processes: [String] = []      // programs whose working folder is in here
    public var changedFiles = 0              // modified + untracked
    public var orphanCommits = false         // detached HEAD that no branch or tag contains
    public var unpushedCommits = 0           // on no remote
    public var mergedInto: String?           // default branch that contains HEAD
    public var pullRequest: PullRequest?
    public var pullRequestMerged = false     // the PR merged with exactly these commits in it
    public var isDefaultBranch = false
    public var privateFiles: [String] = []   // ignored by git, not rebuildable, no identical copy in the main folder
    public var hiddenFiles = 0               // skip-worktree / assume-unchanged: git status can't see edits
    public var lastTouched: Date?
    public init() {}
}

public enum Reason: Hashable, Sendable {
    // keep
    case checkFailed(String), locked, operation, containsWorktree, running([String])
    case changed(Int), orphanCommits, unpushed(Int)
    // your call
    case privateFiles([String]), hiddenFiles(Int), defaultBranch, recent, prOpen(Int), prClosed(Int), notMerged
    // safe
    case prMerged(Int), merged(String)
}

public enum Verdict: Int, Comparable, Sendable {
    case safe, review, keep
    public static func < (a: Verdict, b: Verdict) -> Bool { a.rawValue < b.rawValue }
}

public struct Sizes: Hashable, Sendable {
    public var total: Int64 = 0, modules: Int64 = 0, build: Int64 = 0
    public var rest: Int64 { max(0, total - modules - build) }
    public init(total: Int64 = 0, modules: Int64 = 0, build: Int64 = 0) {
        self.total = total; self.modules = modules; self.build = build
    }
}

public struct Worktree: Identifiable, Hashable, Sendable {
    public var id: String { path }
    public let path: String
    public let repo: String      // main folder of the repo
    public let branch: String?   // nil when detached
    public let head: String
    public var facts: Facts
    public var sizes: Sizes
    public var commitSubject: String
    public var commitDate: Date?

    public init(path: String, repo: String, branch: String?, head: String, facts: Facts,
                sizes: Sizes = Sizes(), commitSubject: String = "", commitDate: Date? = nil) {
        self.path = path; self.repo = repo; self.branch = branch; self.head = head
        self.facts = facts; self.sizes = sizes; self.commitSubject = commitSubject; self.commitDate = commitDate
    }

    public var repoName: String { (repo as NSString).lastPathComponent }
    public var creator: Creator { .from(path: path) }
    public var title: String {
        facts.pullRequest?.title ?? branch ?? (path as NSString).lastPathComponent
    }
}
