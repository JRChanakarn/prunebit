import Foundation
import Testing
@testable import PrunebitCore

@Suite struct SafetyTests {
    var merged: Facts {
        var f = Facts()
        f.mergedInto = "origin/main"
        f.lastTouched = Date(timeIntervalSinceNow: -5 * 86400)
        return f
    }
    func verdict(_ change: (inout Facts) -> Void) -> Verdict {
        var f = merged; change(&f); return Safety.judge(f).verdict
    }

    @Test func mergedCleanAndQuietIsSafe() { #expect(verdict { _ in } == .safe) }

    @Test func anythingThatCouldLoseWorkIsKept() {
        #expect(verdict { $0.failedCheck = "git status" } == .keep)
        #expect(verdict { $0.locked = true } == .keep)
        #expect(verdict { $0.processes = ["node"] } == .keep)
        #expect(verdict { $0.operation = true } == .keep)
        #expect(verdict { $0.containsWorktree = true } == .keep)
        #expect(verdict { $0.changedFiles = 1 } == .keep)
        #expect(verdict { $0.orphanCommits = true } == .keep)
        #expect(verdict { $0.mergedInto = nil; $0.unpushedCommits = 1 } == .keep)
    }

    @Test func unclearCasesAreTheUsersCall() {
        #expect(verdict { $0.privateFiles = [".env.local"] } == .review)
        #expect(verdict { $0.hiddenFiles = 1 } == .review)
        #expect(verdict { $0.isDefaultBranch = true } == .review)
        #expect(verdict { $0.lastTouched = Date() } == .review)
        #expect(verdict { $0.lastTouched = nil } == .review)
        #expect(verdict { $0.mergedInto = nil } == .review)
    }

    @Test func squashMergedPullRequestIsSafeEvenWhenCommitsAreOnNoRemote() {
        #expect(verdict {
            $0.mergedInto = nil; $0.unpushedCommits = 3; $0.pullRequestMerged = true
            $0.pullRequest = PullRequest(number: 7, title: "x", state: "MERGED", headRefOid: "a", url: "")
        } == .safe)
    }

    @Test func creatorComesOnlyFromTheFolder() {
        #expect(Creator.from(path: "/r/.claude/worktrees/agent-1") == .claudeSubagent)
        #expect(Creator.from(path: "/r/.claude/worktrees/members") == .claudeCode)
        #expect(Creator.from(path: "/u/OpenBot/Agents/agent-1/worktrees/x") == .openBot)
        #expect(Creator.from(path: "/u/GitHub/app-claude-fix") == .unknown)
    }

    @Test func statusParserSkipsTheOldNameOfARename() {
        let s = Parsers.status("R  new.txt\0old.txt\0?? a b.txt\0!! node_modules/\0")
        #expect(s == StatusSummary(changed: 2, ignored: ["node_modules/"]))
    }
}
