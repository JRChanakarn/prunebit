import AppKit
import SwiftUI
import PrunebitCore

struct RootView: View {
    @EnvironmentObject var store: Store
    var body: some View {
        Group {
            switch store.screen {
            case .start: StartView()
            case .scanning: ScanningView()
            case .list: ListView()
            case .removing: RemovingView()
            case .summary: SummaryView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .sheet(isPresented: $store.confirming) { ConfirmView().environmentObject(store) }
    }
}

struct StartView: View {
    @EnvironmentObject var store: Store
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(L("Find leftover worktrees", "หา worktree ที่ค้างอยู่ในเครื่อง")).font(.title.bold())
            Text(L("Scan these folders, then pick what to remove from the list. Scanning changes nothing.",
                   "สแกนโฟลเดอร์ข้างล่างนี้ แล้วเลือกจากรายการว่าจะลบอันไหน การสแกนไม่แก้อะไรในเครื่อง"))
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 8) {
                ForEach(store.roots, id: \.self) { root in
                    HStack {
                        Image(systemName: "folder").foregroundStyle(.secondary)
                        Text((root as NSString).abbreviatingWithTildeInPath).lineLimit(1).truncationMode(.middle)
                        Spacer()
                        Button(L("Don't scan this folder", "ไม่ต้องสแกนโฟลเดอร์นี้"), systemImage: "xmark") { store.removeFolder(root) }
                            .labelStyle(.iconOnly).buttonStyle(.borderless)
                    }
                }
                Button(L("Add folder…", "เพิ่มโฟลเดอร์…"), systemImage: "plus") { store.addFolder() }.buttonStyle(.borderless)
            }
            .padding(12).frame(maxWidth: .infinity, alignment: .leading)
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
            Button { store.scan() } label: { Text(L("Scan", "สแกน")).frame(maxWidth: .infinity) }
                .buttonStyle(.borderedProminent).controlSize(.large).keyboardShortcut(.defaultAction)
                .disabled(store.roots.isEmpty)
            HStack(spacing: 6) {
                Toggle(L("Check every day and notify me at", "เช็คให้ทุกวัน แจ้งเตือนเมื่อลบได้ครบ"),
                       isOn: Binding(get: { store.daily }, set: { store.setDaily($0) })).toggleStyle(.checkbox)
                Picker("", selection: $store.threshold) { ForEach([1, 3, 5, 10, 20], id: \.self) { Text("\($0)").tag($0) } }
                    .labelsHidden().fixedSize().accessibilityLabel(L("Worktrees before notifying", "จำนวน worktree ก่อนแจ้งเตือน"))
                Text(L("worktrees", "อัน"))
            }
            .font(.callout).foregroundStyle(.secondary).padding(.top, 6)
            if let error = store.dailyError { Text(error).font(.callout).foregroundStyle(.red) }
        }
        .frame(width: 440).padding()
    }
}

struct ScanningView: View {
    @EnvironmentObject var store: Store
    var body: some View {
        VStack(spacing: 12) {
            if store.progress.total > 0 {
                ProgressView(value: Double(store.progress.done), total: Double(store.progress.total)).frame(width: 260)
                Text(L("Checking \(store.progress.done) of \(store.progress.total) worktrees",
                       "เช็คแล้ว \(store.progress.done) จาก \(store.progress.total) worktree")).monospacedDigit()
            } else {
                ProgressView()
                Text(L("Looking for worktrees…", "กำลังหา worktree…"))
            }
            Text(L("Read-only. Nothing is removed until you confirm.", "อ่านอย่างเดียว ไม่ลบอะไรจนกว่าคุณจะยืนยัน"))
                .font(.callout).foregroundStyle(.secondary)
        }
    }
}

struct Chip: View {
    let creator: Creator
    var count: Int?
    var body: some View {
        HStack(spacing: 5) {
            Circle().fill(creator.color).frame(width: 7, height: 7)
            Text(creator.label + (count.map { " · \($0)" } ?? "")).font(.callout)
        }
        .padding(.horizontal, 8).padding(.vertical, 3)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 6))
    }
}

struct ListView: View {
    @EnvironmentObject var store: Store
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Button(L("Folders", "โฟลเดอร์"), systemImage: "chevron.left") { store.screen = .start }.buttonStyle(.borderless)
                TextField(L("Search name, repo or agent", "ค้นหาชื่องาน repo หรือ agent"), text: $store.search)
                    .textFieldStyle(.roundedBorder)
                Button(L("Scan again", "สแกนใหม่"), systemImage: "arrow.clockwise") { store.scan() }
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
            Divider()
            if groups.isEmpty {
                Text(store.trees.isEmpty ? L("No worktrees in these folders", "ไม่มี worktree ในโฟลเดอร์ที่เลือก")
                                         : L("Nothing matches your search", "ไม่เจอรายการที่ค้นหา"))
                    .foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0, pinnedViews: .sectionHeaders) {
                        ForEach(groups, id: \.self) { verdict in
                            let items = store.visible(verdict)
                            Section {
                                ForEach(items) { tree in
                                    Row(tree: tree)
                                    Divider().padding(.leading, 44)
                                }
                            } header: { GroupHeader(verdict: verdict, items: items) }
                        }
                    }
                }
            }
            Divider()
            HStack(spacing: 12) {
                if store.chosen.isEmpty {
                    Text(L("Tick the worktrees you want to remove", "ติ๊กเลือก worktree ที่อยากลบ")).foregroundStyle(.secondary)
                } else {
                    Text(L("\(store.chosen.count) selected · \(Format.size(store.chosen.total))",
                           "เลือกไว้ \(store.chosen.count) อัน · \(Format.size(store.chosen.total))")).fontWeight(.semibold).monospacedDigit()
                    Button(L("Clear", "ล้างที่เลือก")) { store.picked = [] }.buttonStyle(.link)
                }
                Spacer()
                Text(L("\(Format.size(store.free)) free", "เครื่องว่าง \(Format.size(store.free))")).foregroundStyle(.secondary)
                Button(L("Remove…", "ลบ…")) { store.confirm() }
                    .buttonStyle(.borderedProminent).controlSize(.large).disabled(store.chosen.isEmpty)
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
        }
    }
    private var groups: [Verdict] { [.safe, .review, .keep].filter { !store.visible($0).isEmpty } }
}

struct GroupHeader: View {
    @EnvironmentObject var store: Store
    let verdict: Verdict
    let items: [Worktree]
    var body: some View {
        let all = items.allSatisfy { store.picked.contains($0.id) }
        HStack(spacing: 8) {
            Circle().fill(verdict.color).frame(width: 9, height: 9)
            Text(verdict.label).font(.headline)
            Text("\(items.count) · \(Format.size(items.total))").foregroundStyle(.secondary).monospacedDigit()
            Text(verdict.hint).font(.callout).foregroundStyle(.secondary).lineLimit(1)
            Spacer()
            if verdict != .keep {
                Button(all ? L("Select none", "ไม่เลือกเลย") : L("Select all", "เลือกทั้งหมด")) { store.setAll(items, !all) }
                    .buttonStyle(.link)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
        .background(Color(nsColor: .windowBackgroundColor))
        .overlay(alignment: .bottom) { Divider() }
    }
}

struct Row: View {
    @EnvironmentObject var store: Store
    let tree: Worktree
    var body: some View {
        let open = store.expanded == tree.id
        let on = store.picked.contains(tree.id)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                if tree.verdict == .keep {
                    Image(systemName: "lock.fill").foregroundStyle(.secondary).frame(width: 16)
                        .accessibilityLabel(tree.verdict.label)
                } else {
                    Toggle(tree.title, isOn: Binding(get: { on }, set: { _ in store.toggle(tree) }))
                        .toggleStyle(.checkbox).labelsHidden().frame(width: 16)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(tree.title).lineLimit(1).truncationMode(.middle)
                    Text(tree.repoName + " · " + tree.reasons.map(\.text).joined(separator: " · "))
                        .font(.callout).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 8)
                if tree.creator != .unknown { Chip(creator: tree.creator) }
                Text(Format.size(tree.sizes.total)).monospacedDigit().frame(width: 64, alignment: .trailing)
                Button(open ? L("Hide details", "ซ่อนรายละเอียด") : L("Show details", "ดูรายละเอียด"),
                       systemImage: open ? "chevron.up" : "chevron.down") { store.expanded = open ? nil : tree.id }
                    .labelStyle(.iconOnly).buttonStyle(.borderless)
            }
            .padding(.horizontal, 16).padding(.vertical, 8)
            .contentShape(Rectangle())
            .onTapGesture {
                if tree.verdict == .keep { store.expanded = open ? nil : tree.id } else { store.toggle(tree) }
            }
            if open { DetailView(tree: tree).padding(.leading, 44).padding(.trailing, 16).padding(.bottom, 14) }
        }
        .background(on ? Color.accentColor.opacity(0.12) : .clear)
    }
}

struct DetailView: View {
    let tree: Worktree
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(tree.reasons, id: \.self) { reason in
                    Label { Text(reason.text) } icon: {
                        Image(systemName: icon).foregroundStyle(tree.verdict.color)
                    }
                }
            }
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 14, verticalSpacing: 7) {
                line(L("Made by", "สร้างโดย")) { Chip(creator: tree.creator) }
                line("Repo") { Text(tree.repoName) }
                line("Branch") { Text(tree.branch ?? L("none (detached)", "ไม่มี (detached)")) }
                line(L("Folder", "โฟลเดอร์")) { Text((tree.path as NSString).abbreviatingWithTildeInPath) }
                line(L("Last commit", "commit ล่าสุด")) {
                    Text(tree.commitSubject + (tree.commitDate.map { " · " + Format.ago($0) } ?? ""))
                }
                if let touched = tree.facts.lastTouched {
                    line(L("Last used", "ใช้ล่าสุด")) { Text(Format.ago(touched)) }
                }
                if let pr = tree.facts.pullRequest, let url = URL(string: pr.url) {
                    line("PR") { Link("#\(pr.number)", destination: url) }
                }
            }
            .textSelection(.enabled)
            SizeBar(sizes: tree.sizes)
            HStack {
                Button(L("Show in Finder", "เปิดใน Finder")) {
                    NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: tree.path)])
                }
            }
        }
    }
    private var icon: String {
        switch tree.verdict {
        case .safe: "checkmark.circle.fill"
        case .review: "exclamationmark.triangle.fill"
        case .keep: "lock.fill"
        }
    }
    private func line(_ name: String, @ViewBuilder value: () -> some View) -> some View {
        GridRow {
            Text(name).foregroundStyle(.secondary)
            value().fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct SizeBar: View {
    let sizes: Sizes
    var body: some View {
        let parts: [(String, Int64, Color)] = [
            (L("packages", "แพ็กเกจ"), sizes.modules, Color(red: 0.85, green: 0.47, blue: 0.34)),
            (L("build files", "ไฟล์ build"), sizes.build, .yellow),
            (L("the rest", "อื่นๆ"), sizes.rest, .gray),
        ].filter { $0.1 > 0 }
        VStack(alignment: .leading, spacing: 6) {
            Text(L("What takes the space · ", "อะไรกินพื้นที่ · ") + Format.size(sizes.total)).font(.callout.weight(.semibold))
            GeometryReader { geo in
                HStack(spacing: 0) {
                    ForEach(parts, id: \.0) { part in
                        part.2.frame(width: geo.size.width * CGFloat(part.1) / CGFloat(max(1, sizes.total)))
                    }
                }
            }
            .frame(height: 9).clipShape(Capsule())
            HStack(spacing: 12) {
                ForEach(parts, id: \.0) { part in
                    HStack(spacing: 4) {
                        Circle().fill(part.2).frame(width: 7, height: 7)
                        Text("\(part.0) \(Format.size(part.1))")
                    }
                }
            }
            .font(.caption).foregroundStyle(.secondary)
        }
    }
}

struct ConfirmView: View {
    @EnvironmentObject var store: Store
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L("Remove \(store.chosen.count) worktree\(store.chosen.count == 1 ? "" : "s")?", "ลบ worktree \(store.chosen.count) อัน?")).font(.title3.bold())
            Text(store.checksDone
                 ? L("Each one was checked again just now. Folders are deleted for good; branches and commits stay in the repo.",
                     "เช็คซ้ำทีละอันแล้ว โฟลเดอร์จะถูกลบถาวร ส่วน branch และ commit ยังอยู่ใน repo")
                 : L("Checking each one again before removing…", "กำลังเช็คซ้ำทีละอันก่อนลบ…"))
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            ScrollView {
                VStack(alignment: .leading, spacing: 9) { ForEach(store.chosen) { row($0) } }
                    .frame(maxWidth: .infinity, alignment: .leading).padding(10)
            }
            .frame(height: 260)
            .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 8))
            HStack {
                Spacer()
                Button(L("Cancel", "ยกเลิก"), role: .cancel) { store.cancelConfirm() }.keyboardShortcut(.cancelAction)
                // No default shortcut on purpose: Return must not delete.
                Button(L("Remove \(store.ready.count) · \(Format.size(store.ready.total))",
                         "ลบ \(store.ready.count) อัน · \(Format.size(store.ready.total))"), role: .destructive) { store.removeConfirmed() }
                    .buttonStyle(.borderedProminent).tint(.red)
                    .disabled(!store.checksDone || store.ready.isEmpty)
            }
        }
        .padding(20).frame(width: 520)
    }

    private func row(_ tree: Worktree) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Group {
                switch store.checks[tree.id] ?? .waiting {
                case .waiting: Image(systemName: "circle.dotted").foregroundStyle(.secondary)
                case .ready: Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                case .changed, .gone: Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                }
            }
            .frame(width: 16)
            VStack(alignment: .leading, spacing: 2) {
                Text(tree.title).lineLimit(1).truncationMode(.middle)
                Text(note(tree)).font(.caption)
                    .foregroundStyle(tree.verdict == .review ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Text(Format.size(tree.sizes.total)).monospacedDigit().foregroundStyle(.secondary)
        }
    }

    private func note(_ tree: Worktree) -> String {
        switch store.checks[tree.id] {
        case .changed: RemovalError.changed.text
        case .gone: RemovalError.gone.text
        default: tree.repoName + " · " + tree.reasons.map(\.text).joined(separator: " · ")
        }
    }
}

struct RemovingView: View {
    @EnvironmentObject var store: Store
    var body: some View {
        VStack(spacing: 12) {
            ProgressView(value: Double(store.progress.done), total: Double(max(1, store.progress.total))).frame(width: 300)
            Text(L("Removed \(store.progress.done) of \(store.progress.total)", "ทำแล้ว \(store.progress.done) จาก \(store.progress.total)")).monospacedDigit()
            Text(store.removingNow?.title ?? " ").foregroundStyle(.secondary).lineLimit(1)
            Button(L("Stop after this one", "หยุดหลังอันนี้")) { store.stopRemoving() }
        }
        .padding()
    }
}

struct SummaryView: View {
    @EnvironmentObject var store: Store
    @State private var copied = false
    static let tip = "When your work in a git worktree is merged, remove it with `git worktree remove <path>` (never --force)."
    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                Text(Format.size(store.outcome.removed.total)).font(.system(size: 52, weight: .bold)).foregroundStyle(.green)
                Text(L("\(store.outcome.removed.count) worktree\(store.outcome.removed.count == 1 ? "" : "s") removed · \(Format.size(store.free)) free now",
                       "ลบไป \(store.outcome.removed.count) worktree · ตอนนี้ว่าง \(Format.size(store.free))")).font(.title3.weight(.semibold))
                if store.outcome.freed < store.outcome.removed.total / 2 {
                    Text(L("Free space has gone up by \(Format.size(store.outcome.freed)) so far. macOS can take a while to give space back, and packages shared with other projects stay.",
                           "พื้นที่ว่างเพิ่มขึ้นแล้ว \(Format.size(store.outcome.freed)) macOS อาจใช้เวลาคืนพื้นที่ และแพ็กเกจที่ใช้ร่วมกับโปรเจ็คอื่นจะยังอยู่"))
                        .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 440)
                }
                ForEach(store.outcome.failed, id: \.tree.id) { item in
                    Label { Text(item.tree.title).bold() + Text("  " + item.error.text) } icon: {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    }
                    .frame(maxWidth: 480, alignment: .leading)
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text(L("Stop the pile-up", "กันไม่ให้ค้างอีก")).font(.headline)
                    Text(L("Add this line to CLAUDE.md or AGENTS.md so agents clean up after themselves:",
                           "ใส่บรรทัดนี้ใน CLAUDE.md หรือ AGENTS.md ให้ agent ลบ worktree เองเมื่องานเสร็จ:")).foregroundStyle(.secondary)
                    Text(Self.tip).font(.callout.monospaced()).textSelection(.enabled)
                    Button(copied ? L("Copied", "คัดลอกแล้ว") : L("Copy line", "คัดลอกบรรทัดนี้")) {
                        NSPasteboard.general.clearContents()
                        copied = NSPasteboard.general.setString(Self.tip, forType: .string)
                    }
                }
                .padding(14).frame(maxWidth: 480, alignment: .leading)
                .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10)).padding(.top, 12)
                Button(L("Back to the list", "กลับไปที่รายการ")) { store.screen = .list }.buttonStyle(.borderedProminent).controlSize(.large).padding(.top, 8)
            }
            .padding(30).frame(maxWidth: .infinity)
        }
    }
}
