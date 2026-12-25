import SwiftUI
import PrunebitCore

/// English by default, Thai when the Mac's first language is Thai.
private let thai = Locale.preferredLanguages.first?.hasPrefix("th") ?? false // try it: Prunebit -AppleLanguages "(th)"
func L(_ english: String, _ thaiText: String) -> String { thai ? thaiText : english }

enum Format {
    static func size(_ bytes: Int64) -> String {
        bytes >= 1_000_000_000 ? String(format: "%.1f GB", Double(bytes) / 1e9) : "\(max(0, bytes) / 1_000_000) MB"
    }
    static func ago(_ date: Date) -> String {
        let f = RelativeDateTimeFormatter()
        f.locale = Locale(identifier: thai ? "th" : "en")
        return f.localizedString(for: date, relativeTo: Date())
    }
}

extension Array where Element == Worktree {
    var total: Int64 { reduce(0) { $0 + $1.sizes.total } }
}

extension Creator {
    var label: String { name ?? L("Unknown creator", "ไม่ทราบผู้สร้าง") }
    var color: Color {
        switch self {
        case .claudeCode, .claudeSubagent: Color(red: 0.85, green: 0.47, blue: 0.34)
        case .openBot: .purple
        case .codex: .teal
        case .cursor: .indigo
        case .unknown: .gray
        }
    }
}

extension Verdict {
    var color: Color { switch self { case .safe: Theme.dry; case .review: Theme.yellow; case .keep: Theme.leaf } }
    var picture: String { switch self { case .safe: "twig-dry.png"; case .review: "twig-yellow.png"; case .keep: "twig-green.png" } }
    var label: String {
        switch self {
        case .safe: L("Safe to remove", "ลบได้")
        case .review: L("Your call", "ให้คุณตัดสินใจ")
        case .keep: L("Keep", "เก็บไว้")
        }
    }
    var hint: String {
        switch self {
        case .safe: L("Merged, nothing would be lost", "merge แล้ว ไม่มีอะไรหาย")
        case .review: L("Read the reason first", "อ่านเหตุผลก่อนเลือก")
        case .keep: L("Has unsaved work or is in use", "มีงานค้างหรือกำลังใช้อยู่")
        }
    }
}

extension Reason {
    var text: String {
        switch self {
        case .checkFailed(let what): L("Couldn't check it (\(what))", "เช็กไม่สำเร็จ (\(what))")
        case .locked: L("Locked, an agent may be using it", "ถูกล็อกอยู่ อาจมี agent ใช้งาน")
        case .operation: L("A rebase or merge is unfinished", "มี rebase หรือ merge ค้างอยู่")
        case .containsWorktree: L("Another worktree is inside it", "มี worktree อื่นอยู่ข้างใน")
        case .running(let names): L("Running inside: ", "มีโปรแกรมรันอยู่ข้างใน: ") + names.joined(separator: ", ")
        case .changed(let n): L("\(n) uncommitted file\(n == 1 ? "" : "s")", "มีไฟล์ยังไม่ commit \(n) รายการ")
        case .orphanCommits: L("Has commits that are on no branch", "มี commit ที่ไม่อยู่ใน branch ไหนเลย")
        case .unpushed(let n): L("\(n) commit\(n == 1 ? "" : "s") not pushed", "มี commit ยังไม่ push \(n) อัน")
        case .privateFiles(let files):
            L("Has files that git ignores and you'd lose: ", "มีไฟล์ที่ git ไม่ได้เก็บไว้ ลบแล้วหาย: ")
                + files.prefix(4).joined(separator: ", ") + (files.count > 4 ? " +\(files.count - 4)" : "")
        case .hiddenFiles(let n): L("\(n) file\(n == 1 ? "" : "s") hidden from git status", "มี \(n) ไฟล์ที่ถูกซ่อนจาก git status")
        case .defaultBranch: L("Checkout of the main branch", "เป็นโฟลเดอร์ของ branch หลัก")
        case .recent: L("Used in the last 24 hours", "เพิ่งใช้ใน 24 ชั่วโมงที่ผ่านมา")
        case .prOpen(let n): L("PR #\(n) is still open", "PR #\(n) ยังเปิดอยู่")
        case .prClosed(let n): L("PR #\(n) was closed without merging", "PR #\(n) ปิดไปโดยไม่ได้ merge")
        case .notMerged: L("Pushed, but not merged yet", "push แล้ว แต่ยังไม่ merge")
        case .prMerged(let n): L("PR #\(n) merged", "PR #\(n) merge แล้ว")
        case .merged(let ref): L("Everything is already in \(ref)", "ทุก commit อยู่ใน \(ref) แล้ว")
        }
    }
}

extension RemovalError {
    var text: String {
        switch self {
        case .changed: L("Kept: it changed after the scan", "เก็บไว้: มีการเปลี่ยนแปลงหลังสแกน")
        case .gone: L("Already gone", "ไม่อยู่แล้ว")
        case .git(let message): L("Git refused: ", "git ไม่ยอมลบ: ") + message
        }
    }
}
