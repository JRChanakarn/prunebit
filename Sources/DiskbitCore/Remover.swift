import Foundation

public enum Recheck: Sendable {
    case ready(Worktree)
    case changed(Worktree) // still there, but no longer what the user agreed to
    case gone
}

public enum RemovalError: Error, Hashable, Sendable {
    case changed, gone, git(String)
}

/// The only code that deletes. Uses `git worktree remove` without --force, so git refuses too if files changed.
/// The branch and its commits stay in the repo.
public enum Remover {
    /// Look at one worktree again, now, and compare with what the user saw.
    public static func recheck(_ seen: Worktree) -> Recheck {
        let entries = Scanner.list(seen.repo) ?? []
        let paths = entries.map { realPath($0.path) }
        guard let entry = entries.dropFirst().first(where: { realPath($0.path) == seen.path }), !entry.prunable
        else { return .gone }
        var now = Scanner.inspect(repo: seen.repo, entry: entry, siblings: paths, folders: Scanner.workingFolders(),
                                  defaults: Scanner.defaultRefs(seen.repo))
        now.sizes = seen.sizes
        let same = now.head == seen.head && now.branch == seen.branch
            && now.verdict != .keep && now.verdict <= seen.verdict
            && Set(now.facts.privateFiles).isSubset(of: seen.facts.privateFiles)
        return same ? .ready(now) : .changed(now)
    }

    /// Rechecks, then removes. Blocking.
    public static func remove(_ seen: Worktree) -> Result<Void, RemovalError> {
        switch recheck(seen) {
        case .gone: return .failure(.gone)
        case .changed: return .failure(.changed)
        case .ready: break
        }
        let result = Git.run(seen.repo, ["worktree", "remove", seen.path], mergeStderr: true)
        return result.ok ? .success(()) : .failure(.git(result.trimmed))
    }
}
