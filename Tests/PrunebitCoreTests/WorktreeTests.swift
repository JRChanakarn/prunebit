import Foundation
import Testing
@testable import PrunebitCore

/// Real git repos in a temporary folder. Nothing outside it is touched.
@Suite final class WorktreeTests {
    let base: String, repo: String

    init() throws {
        base = realPath(NSTemporaryDirectory()) + "/prunebit-" + UUID().uuidString
        repo = base + "/app"
        try FileManager.default.createDirectory(atPath: repo, withIntermediateDirectories: true)
        git(repo, "init", "-q", "-b", "main")
        git(repo, "config", "user.email", "test@example.com")
        git(repo, "config", "user.name", "Test")
        git(repo, "config", "commit.gpgsign", "false")
        write(repo + "/.gitignore", "node_modules\n.env.local\n")
        write(repo + "/a.txt", "one")
        git(repo, "add", "."); git(repo, "commit", "-qm", "first")
    }
    deinit { try? FileManager.default.removeItem(atPath: base) }

    @discardableResult func git(_ dir: String, _ args: String...) -> ShellResult { Git.run(dir, args, mergeStderr: true) }
    func write(_ path: String, _ text: String) {
        try? FileManager.default.createDirectory(atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        try! text.write(toFile: path, atomically: true, encoding: .utf8)
    }
    func exists(_ path: String) -> Bool { FileManager.default.fileExists(atPath: path) }

    /// A worktree with every timestamp moved a week back.
    func add(_ name: String, branch: String? = nil) -> String {
        let path = base + "/" + name
        #expect(git(repo, "worktree", "add", "-q", "-b", branch ?? name, path).ok)
        age(path)
        return path
    }
    func age(_ path: String) {
        let dir = git(path, "rev-parse", "--absolute-git-dir").trimmed
        for file in [dir + "/logs/HEAD", dir + "/index", dir + "/HEAD", path] {
            try? FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -7 * 86400)], ofItemAtPath: file)
        }
    }
    func scan(_ path: String) -> Worktree { Scanner.scan(roots: [base]).first { $0.path == path }! }

    @Test func removesAMergedWorktreeAndKeepsItsBranch() {
        let path = add("done")
        write(path + "/node_modules/x/index.js", "x"); age(path)
        let tree = scan(path)
        #expect(tree.verdict == .safe)
        #expect(tree.sizes.modules > 0)
        #expect((try? Remover.remove(tree).get()) != nil)
        #expect(!exists(path))
        #expect(git(repo, "show-ref", "--verify", "refs/heads/done").ok)
    }

    @Test func neverListsTheMainFolder() {
        _ = add("x")
        #expect(!Scanner.scan(roots: [base]).contains { $0.path == repo })
    }

    @Test func fileAddedAfterTheScanStopsRemoval() {
        let path = add("late"); let tree = scan(path)
        write(path + "/new.txt", "work")
        #expect(throws: RemovalError.changed) { try Remover.remove(tree).get() }
        #expect(exists(path + "/new.txt"))
    }

    @Test func untrackedFilesAreSeenEvenWhenTheUsersConfigHidesThem() {
        git(repo, "config", "status.showUntrackedFiles", "no")
        let path = add("hidden"); write(path + "/new.txt", "work")
        #expect(scan(path).verdict == .keep)
    }

    @Test func commitAfterTheScanStopsRemoval() {
        let path = add("commit"); let tree = scan(path)
        write(path + "/b.txt", "b"); git(path, "add", "."); git(path, "commit", "-qm", "more")
        #expect(throws: RemovalError.changed) { try Remover.remove(tree).get() }
        #expect(exists(path))
        #expect(scan(path).reasons == [.unpushed(2)])
    }

    @Test func lockAfterTheScanStopsRemoval() {
        let path = add("locked"); let tree = scan(path)
        git(repo, "worktree", "lock", path)
        #expect(throws: RemovalError.changed) { try Remover.remove(tree).get() }
        #expect(exists(path))
    }

    @Test func aProgramRunningInsideStopsRemoval() throws {
        let path = add("busy"); let tree = scan(path)
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sleep"); p.arguments = ["30"]
        p.currentDirectoryURL = URL(fileURLWithPath: path)
        try p.run(); defer { p.terminate(); p.waitUntilExit() }
        #expect(throws: RemovalError.changed) { try Remover.remove(tree).get() }
        #expect(exists(path))
    }

    @Test func ignoredEnvFileNeedsTheUserUnlessTheMainFolderHasTheSameOne() {
        let path = add("env"); write(path + "/.env.local", "KEY=1"); age(path)
        #expect(scan(path).reasons == [.privateFiles([".env.local"])])
        write(repo + "/.env.local", "KEY=1")
        #expect(scan(path).verdict == .safe)
        write(repo + "/.env.local", "KEY=2")
        #expect(scan(path).verdict == .review)
    }

    @Test func freshWorktreeIsNotSafeYet() {
        let path = base + "/fresh"
        git(repo, "worktree", "add", "-q", "-b", "fresh", path)
        #expect(scan(path).reasons == [.recent])
    }

    @Test func aLongLivedCheckoutOfTheDefaultBranchIsNotSafe() {
        git(base, "clone", "-q", "--bare", repo, base + "/origin.git")
        git(repo, "remote", "add", "origin", base + "/origin.git"); git(repo, "fetch", "-q")
        let path = add("release")
        git(path, "branch", "-q", "--set-upstream-to=origin/main"); age(path)
        #expect(scan(path).reasons == [.defaultBranch])
    }

    @Test func commitsOnNoBranchAreKept() {
        let path = base + "/detached"
        git(repo, "worktree", "add", "-q", "--detach", path)
        write(path + "/c.txt", "c"); git(path, "add", "."); git(path, "commit", "-qm", "loose")
        #expect(scan(path).reasons.contains(.orphanCommits))
    }

    @Test func scanningChangesNothing() {
        let path = add("still")
        let index = git(path, "rev-parse", "--absolute-git-dir").trimmed + "/index"
        let before = modified(index)
        _ = scan(path)
        #expect(modified(index) == before)
    }
}
