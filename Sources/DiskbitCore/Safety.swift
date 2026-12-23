import Foundation

/// The one place that decides what may be removed. Pure: facts in, verdict and reasons out.
public enum Safety {
    public static let recentWindow: TimeInterval = 24 * 3600

    public static func judge(_ f: Facts, now: Date = Date()) -> (verdict: Verdict, reasons: [Reason]) {
        let merged = f.pullRequestMerged || f.mergedInto != nil

        var keep: [Reason] = []
        if let check = f.failedCheck { keep.append(.checkFailed(check)) }
        if f.locked { keep.append(.locked) }
        if !f.processes.isEmpty { keep.append(.running(f.processes)) }
        if f.operation { keep.append(.operation) }
        if f.containsWorktree { keep.append(.containsWorktree) }
        if f.changedFiles > 0 { keep.append(.changed(f.changedFiles)) }
        if f.orphanCommits { keep.append(.orphanCommits) }
        if !merged, f.unpushedCommits > 0 { keep.append(.unpushed(f.unpushedCommits)) }
        if !keep.isEmpty { return (.keep, keep) }

        var review: [Reason] = []
        if !f.privateFiles.isEmpty { review.append(.privateFiles(f.privateFiles)) }
        if f.hiddenFiles > 0 { review.append(.hiddenFiles(f.hiddenFiles)) }
        if f.isDefaultBranch { review.append(.defaultBranch) }
        // A worktree an agent just made has no commits yet, so it looks "merged". Leave it a day.
        if f.lastTouched.map({ now.timeIntervalSince($0) < recentWindow }) ?? true { review.append(.recent) }
        if !merged {
            switch f.pullRequest {
            case let pr? where pr.state == "OPEN": review.append(.prOpen(pr.number))
            case let pr? where pr.state == "CLOSED": review.append(.prClosed(pr.number))
            default: review.append(.notMerged)
            }
        }
        if !review.isEmpty { return (.review, review) }

        if f.pullRequestMerged, let pr = f.pullRequest { return (.safe, [.prMerged(pr.number)]) }
        return (.safe, [.merged(f.mergedInto ?? "")])
    }
}

extension Worktree {
    public var verdict: Verdict { Safety.judge(facts).verdict }
    public var reasons: [Reason] { Safety.judge(facts).reasons }
}
