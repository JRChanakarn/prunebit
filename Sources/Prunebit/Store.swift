import AppKit
import ServiceManagement
import SwiftUI
import UserNotifications
import PrunebitCore

enum Settings {
    static var roots: [String] {
        get { UserDefaults.standard.stringArray(forKey: "roots") ?? Scanner.defaultRoots() }
        set { UserDefaults.standard.set(newValue, forKey: "roots") }
    }
    static var threshold: Int {
        get { UserDefaults.standard.object(forKey: "threshold") as? Int ?? 5 }
        set { UserDefaults.standard.set(newValue, forKey: "threshold") }
    }
}

@MainActor
final class Store: ObservableObject {
    enum Screen { case start, scanning, list, removing, summary }
    enum Check { case waiting, ready, changed, gone }
    struct Outcome { var removed: [Worktree] = [], failed: [(tree: Worktree, error: RemovalError)] = [], freed: Int64 = 0 }

    @Published var screen: Screen = .start
    @Published var trees: [Worktree] = []
    @Published var picked: Set<String> = []
    @Published var expanded: String?
    @Published var search = ""
    @Published var progress: (done: Int, total: Int) = (0, 0)
    @Published var confirming = false
    @Published var checks: [String: Check] = [:]
    @Published var outcome = Outcome()
    @Published var removingNow: Worktree?
    @Published var free: Int64 = 0
    @Published var scannedAt: Date?
    @Published var roots = Settings.roots
    @Published var threshold = Settings.threshold { didSet { Settings.threshold = threshold } }
    @Published var daily = false
    @Published var dailyError: String?
    private var stopRequested = false
    private var checkRound = 0
    private var scanning = false

    var safe: [Worktree] { trees.filter { $0.verdict == .safe } }
    var review: [Worktree] { trees.filter { $0.verdict == .review } }
    var keep: [Worktree] { trees.filter { $0.verdict == .keep } }
    var chosen: [Worktree] { trees.filter { picked.contains($0.id) && $0.verdict != .keep } }
    var canScan: Bool { !scanning && !confirming && screen != .removing }
    var checksDone: Bool { chosen.allSatisfy { (checks[$0.id] ?? .waiting) != .waiting } }
    var ready: [Worktree] { chosen.filter { checks[$0.id] == .ready } }

    // MARK: Scan

    func readDaily() { daily = SMAppService.agent(plistName: DailyCheck.plist).status == .enabled }

    func scan() {
        guard canScan else { return }
        scanning = true
        screen = .scanning
        progress = (0, 0)
        let roots = roots
        Task {
            let found = await Task.detached(priority: .userInitiated) {
                Scanner.scan(roots: roots) { done, total in
                    Task { @MainActor [weak self] in
                        guard let self, done >= self.progress.done else { return }
                        self.progress = (done, total)
                    }
                }
            }.value
            show(found)
            scanning = false
        }
    }

    func show(_ found: [Worktree]) {
        trees = found
        picked = [] // the user picks; nothing is ticked for them
        expanded = nil
        search = ""
        free = Scanner.freeSpace()
        scannedAt = Date()
        screen = .list
    }

    func toggle(_ tree: Worktree) {
        guard tree.verdict != .keep else { return }
        if picked.remove(tree.id) == nil { picked.insert(tree.id) }
    }

    /// What the search leaves of one group.
    func visible(_ verdict: Verdict) -> [Worktree] {
        let words = search.lowercased().split(separator: " ")
        return trees.filter { tree in
            let text = [tree.title, tree.branch ?? "", tree.path, tree.creator.label].joined(separator: " ").lowercased()
            return tree.verdict == verdict && words.allSatisfy { text.contains($0) }
        }
    }

    func setAll(_ items: [Worktree], _ on: Bool) {
        let ids = items.filter { $0.verdict != .keep }.map(\.id)
        if on { picked.formUnion(ids) } else { picked.subtract(ids) }
    }

    // MARK: Confirm and remove

    func confirm() {
        let items = chosen
        guard !items.isEmpty else { return }
        checks = [:]
        checkRound += 1
        confirming = true
        let round = checkRound
        Task {
            await withTaskGroup(of: (String, Check).self) { group in
                var queue = items.makeIterator()
                func next() {
                    guard let tree = queue.next() else { return }
                    group.addTask(priority: .userInitiated) {
                        switch Remover.recheck(tree) {
                        case .ready: (tree.id, .ready)
                        case .changed: (tree.id, .changed)
                        case .gone: (tree.id, .gone)
                        }
                    }
                }
                for _ in 0..<4 { next() }
                for await (id, check) in group {
                    guard round == checkRound, confirming else { group.cancelAll(); return }
                    checks[id] = check
                    next()
                }
            }
        }
    }

    func cancelConfirm() { checkRound += 1; confirming = false }

    func removeConfirmed() {
        guard confirming, checksDone, !ready.isEmpty else { return }
        let items = ready
        outcome = Outcome()
        outcome.failed = chosen.compactMap { tree in
            switch checks[tree.id] {
            case .changed: (tree, .changed)
            case .gone: (tree, .gone)
            default: nil
            }
        }
        confirming = false
        stopRequested = false
        progress = (0, items.count)
        screen = .removing
        Task {
            let before = Scanner.freeSpace()
            for tree in items {
                if stopRequested { break }
                removingNow = tree
                switch await Task.detached(priority: .userInitiated, operation: { Remover.remove(tree) }).value {
                case .success: outcome.removed.append(tree)
                case .failure(let error): outcome.failed.append((tree, error))
                }
                progress.done += 1
            }
            removingNow = nil
            free = Scanner.freeSpace()
            outcome.freed = max(0, free - before)
            let gone = Set(outcome.removed.map(\.id))
            trees.removeAll { gone.contains($0.id) }
            picked.subtract(gone)
            screen = .summary
        }
    }

    func stopRemoving() { stopRequested = true }

    // MARK: Settings

    func addFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = true
        guard panel.runModal() == .OK else { return }
        for url in panel.urls where !roots.contains(url.path) { roots.append(url.path) }
        Settings.roots = roots
    }

    func removeFolder(_ path: String) {
        roots.removeAll { $0 == path }
        Settings.roots = roots
    }

    func setDaily(_ on: Bool) {
        dailyError = nil
        let service = SMAppService.agent(plistName: DailyCheck.plist)
        Task {
            do {
                if on {
                    guard Bundle.main.bundleIdentifier != nil,
                          try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) else {
                        dailyError = L("Allow notifications for Prunebit in System Settings first.",
                                       "เปิดการแจ้งเตือนของ Prunebit ใน System Settings ก่อน")
                        return
                    }
                    try service.register()
                } else { try await service.unregister() }
            } catch { dailyError = error.localizedDescription }
            daily = service.status == .enabled
            if on, service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
        }
    }
}
