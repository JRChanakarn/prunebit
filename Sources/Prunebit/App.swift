import AppKit
import SwiftUI
import UserNotifications
import PrunebitCore

@main
@MainActor
enum Main {
    static func main() {
        let arguments = CommandLine.arguments
        if arguments.contains("--dump") { dump(); return }        // print one read-only scan and exit
        if arguments.contains("--check") { DailyCheck.run(); return } // started by launchd once a day
        Art.registerFont()
        #if DEBUG
        if let i = arguments.firstIndex(of: "--snapshot"), arguments.count > i + 1 {
            Snapshots.render(to: arguments[i + 1]); return
        }
        if let i = arguments.firstIndex(of: "--smoke"), arguments.count > i + 2 {
            Snapshots.smoke(arguments[i + 1], picturesIn: arguments[i + 2]); return
        }
        #endif
        PrunebitApp.main()
    }

    private static func dump() {
        for w in Scanner.scan(roots: Settings.roots) {
            print("\(w.verdict)\t\(Format.size(w.sizes.total))\t\(w.repoName)\t\(w.branch ?? "detached")\t\(w.creator.label)\t\(w.reasons.map(\.text).joined(separator: ", "))")
        }
    }
}

struct PrunebitApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var store = Store()

    var body: some Scene {
        Window("Prunebit", id: "main") {
            RootView().environmentObject(store)
                .frame(minWidth: 460, minHeight: 480)
                .task { store.readDaily() }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 500, height: 520)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button(L("Scan", "สแกน")) { store.scan() }
                    .keyboardShortcut("r").disabled(!store.canScan)
            }
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

/// Scan only. It never removes anything; it just says how much is waiting.
enum DailyCheck {
    static let plist = "com.jrchanakarn.prunebit.check.plist"

    static func run() {
        guard Bundle.main.bundleIdentifier != nil else { return }
        let safe = Scanner.scan(roots: Settings.roots).filter { $0.verdict == .safe }
        guard safe.count >= Settings.threshold else { return }
        let content = UNMutableNotificationContent()
        content.title = L("\(safe.count) finished worktrees can go", "ลบ worktree ที่เสร็จแล้วได้ \(safe.count) อัน")
        content.body = L("Up to \(Format.size(safe.total)) back. Open Prunebit to review.",
                         "ได้คืนสูงสุด \(Format.size(safe.total)) เปิด Prunebit เพื่อดูก่อนลบ")
        let done = DispatchSemaphore(value: 0)
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "daily", content: content, trigger: nil)) { _ in
            done.signal()
        }
        _ = done.wait(timeout: .now() + 5)
    }
}
