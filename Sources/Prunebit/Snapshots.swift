#if DEBUG
import AppKit
import SwiftUI
import PrunebitCore

/// `Prunebit --snapshot <folder>` draws every screen with made-up data, for checking the design.
@MainActor
enum Snapshots {
    static func render(to folder: String) {
        NSApplication.shared.setActivationPolicy(.prohibited)
        try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        let store = Store()
        store.roots = ["/Users/me/Code"]
        shoot("start", RootView(), store, folder)
        shoot("start-dark", RootView(), store, folder, dark: true)
        store.screen = .scanning
        store.progress = (41, 95)
        shoot("scanning", RootView(), store, folder)
        store.show(sample)
        store.free = 21_400_000_000
        shoot("list", RootView(), store, folder)
        store.setAll(store.safe, true)
        shoot("list-selected", RootView(), store, folder)
        store.expanded = sample[3].id
        shoot("list-picked", RootView(), store, folder, dark: true)
        store.picked.insert(sample[3].id)
        for tree in store.chosen { store.checks[tree.id] = .ready }
        store.checks[sample[1].id] = .changed
        shoot("confirm", ConfirmView(), store, folder, size: NSSize(width: 520, height: 440))
        store.screen = .removing
        store.progress = (1, 3)
        store.outcome = .init(removed: Array(sample.prefix(1)), failed: [(sample[1], .changed)], freed: 1_400_000_000)
        store.removingNow = sample[2]
        shoot("removing", RootView(), store, folder)
        film(store, folder)
        store.outcome = .init(removed: Array(sample.prefix(1)), failed: [(sample[1], .changed)], freed: 1_400_000_000)
        store.screen = .summary
        shoot("summary", RootView(), store, folder)
        shoot("summary-dark", RootView(), store, folder, dark: true)
    }

    /// `Prunebit --smoke <repo folder> <pictures folder>` runs the real flow, deletion included.
    /// Only accepts a folder with a `.prunebit-smoke` marker, so it can't be pointed at real work.
    static func smoke(_ root: String, picturesIn folder: String) {
        guard FileManager.default.fileExists(atPath: root + "/.prunebit-smoke") else { print("no marker, refusing"); return }
        NSApplication.shared.setActivationPolicy(.prohibited)
        func wait(_ what: String, _ done: () -> Bool) {
            let limit = Date().addingTimeInterval(30)
            while !done() {
                if Date() > limit { print("TIMEOUT \(what)"); exit(1) }
                RunLoop.main.run(until: Date().addingTimeInterval(0.05))
            }
        }
        let store = Store()
        store.roots = [root]
        // The real window behind everything else, so its growing and shrinking is checked too.
        let window = NSWindow(contentRect: NSRect(x: 300, y: 200, width: 500, height: 520),
                              styleMask: [.titled, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        window.contentView = NSHostingView(rootView: RootView().environmentObject(store))
        window.orderBack(nil)
        func size(_ step: String) {
            RunLoop.main.run(until: Date().addingTimeInterval(0.6))
            print("window \(step): \(Int(window.frame.width))×\(Int(window.frame.height)), centre \(Int(window.frame.midX)),\(Int(window.frame.midY))")
        }
        size("start")
        store.scan()
        wait("scan") { store.screen == .list }
        size("list")
        print("found \(store.trees.count): safe \(store.safe.count), review \(store.review.count), keep \(store.keep.count)")
        store.setAll(store.safe, true)
        store.confirm()
        wait("recheck") { store.checksDone }
        print("ready \(store.ready.map(\.title).sorted())")
        store.removeConfirmed()
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        size("removing")
        wait("remove") { store.screen == .summary }
        print("removed \(store.outcome.removed.map(\.title).sorted()), failed \(store.outcome.failed.map { "\($0.tree.title): \($0.error)" })")
        size("summary")
        store.screen = .list
        size("back to list")
        shoot("smoke-summary", RootView(), store, folder)
    }

    private static func shoot(_ name: String, _ view: some View, _ store: Store, _ folder: String,
                              size: NSSize? = nil, dark: Bool = false) {
        let big = store.screen == .list || store.screen == .removing
        let size = size ?? (big ? NSSize(width: 860, height: 680) : NSSize(width: 500, height: 520))
        let host = NSHostingView(rootView: view.environmentObject(store).frame(width: size.width, height: size.height))
        let window = NSWindow(contentRect: NSRect(origin: NSPoint(x: -9000, y: -9000), size: size),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        window.contentView = host
        window.orderBack(nil)
        RunLoop.main.run(until: Date().addingTimeInterval(1.3))
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
        host.cacheDisplay(in: host.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: folder + "/\(name).png"))
        window.orderOut(nil)
    }

    /// Frames of one row being cut, to check the motion.
    private static func film(_ store: Store, _ folder: String) {
        let size = NSSize(width: 860, height: 680)
        let host = NSHostingView(rootView: RootView().environmentObject(store).frame(width: size.width, height: size.height))
        let window = NSWindow(contentRect: NSRect(origin: NSPoint(x: -9000, y: -9000), size: size),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: .aqua)
        window.contentView = host
        window.orderBack(nil)
        RunLoop.main.run(until: Date().addingTimeInterval(0.8))
        store.snipped = [sample[2].id]
        for i in 0..<9 {
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
            guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
            host.cacheDisplay(in: host.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: folder + "/cut\(i).png"))
        }
        window.orderOut(nil)
        store.snipped = []
        store.removingNow = nil
    }

    private static let sample: [Worktree] = {
        func make(_ name: String, _ folder: String, _ gb: Double, _ change: (inout Facts) -> Void) -> Worktree {
            var f = Facts()
            f.lastTouched = Date(timeIntervalSinceNow: -12 * 86400)
            f.mergedInto = "origin/main"
            change(&f)
            let total = Int64(gb * 1e9)
            return Worktree(path: "/Users/me/Code/shop" + folder, repo: "/Users/me/Code/shop", branch: name, head: "a", facts: f,
                            sizes: Sizes(total: total, modules: total * 7 / 10, build: total / 5),
                            commitSubject: "feat: " + name, commitDate: Date(timeIntervalSinceNow: -12 * 86400))
        }
        return [
            make("feat/checkout", "/.claude/worktrees/checkout", 1.4) {
                $0.pullRequestMerged = true
                $0.pullRequest = PullRequest(number: 231, title: "Checkout: business plan", state: "MERGED", headRefOid: "a", url: "https://example.com")
            },
            make("fix/login", "/.claude/worktrees/agent-12", 1.1) { _ in },
            make("chore/readme", "-readme", 0.3) { _ in },
            make("feat/line-shop", "/.claude/worktrees/line", 0.9) { $0.privateFiles = [".env.local"]; $0.mergedInto = nil },
            make("feat/search", "-search", 0.7) { $0.changedFiles = 7 },
            make("fix/upload", "/.claude/worktrees/upload", 0.6) { $0.processes = ["node"] },
        ]
    }()
}
#endif
