import AppKit
import SwiftUI
import PrunebitCore

struct Chip: View {
    let creator: Creator
    var count: Int?
    var body: some View {
        HStack(spacing: 5) {
            Circle().fill(creator.color).frame(width: 7, height: 7)
            Text(creator.label + (count.map { " \($0)" } ?? "")).font(Theme.text(12))
        }
        .padding(.horizontal, 8).padding(.vertical, 3)
        .background(Theme.well, in: Capsule())
    }
}

struct ListView: View {
    @Environment(\.accessibilityReduceMotion) private var still
    @EnvironmentObject var store: Store
    private var cutting: Bool { store.screen == .removing }
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Button { store.screen = .start } label: { Label(L("Folders", "โฟลเดอร์"), systemImage: "chevron.left") }
                    .buttonStyle(QuietButton()).disabled(cutting)
                HStack(spacing: 7) {
                    Image(systemName: "magnifyingglass").foregroundStyle(Theme.soft)
                    TextField(L("Search name, repo or agent", "ค้นหาชื่องาน repo หรือ agent"), text: $store.search).textFieldStyle(.plain).disabled(cutting)
                    if !store.search.isEmpty {
                        Button(L("Clear search", "ล้างคำค้น"), systemImage: "xmark.circle.fill") { store.search = "" }
                            .labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(Theme.soft)
                    }
                }
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(Theme.paper, in: Capsule()).overlay { Capsule().strokeBorder(Theme.line) }
                Button { store.scan() } label: { Label(L("Scan again", "สแกนใหม่"), systemImage: "arrow.clockwise") }
                    .buttonStyle(QuietButton()).disabled(cutting)
            }
            .padding(.leading, 86).padding(.trailing, 16).frame(height: 58) // clear of the window buttons
            .background { Sky() }
            if groups.isEmpty {
                Text(store.trees.isEmpty ? L("No worktrees in these folders", "ไม่มี worktree ในโฟลเดอร์ที่เลือก")
                                         : L("Nothing matches your search", "ไม่เจอรายการที่ค้นหา"))
                    .foregroundStyle(Theme.soft).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { scroll in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 0, pinnedViews: .sectionHeaders) {
                            ForEach(groups, id: \.self) { verdict in
                                let items = store.visible(verdict)
                                Section {
                                    ForEach(Array(items.enumerated()), id: \.element.id) { index, tree in
                                        CutRow(tree: tree, order: index).zIndex(store.snipped.contains(tree.id) || store.removingNow?.id == tree.id ? 1 : 0)
                                    }
                                } header: { GroupHeader(verdict: verdict, items: items) }
                            }
                        }
                    }
                    .onChange(of: store.removingNow?.id) { _, id in
                        guard let id else { return }
                        withAnimation(still ? nil : .easeOut(duration: 0.2)) { scroll.scrollTo(id, anchor: .center) }
                    }
                }
            }
            Rectangle().fill(Theme.line).frame(height: 1)
            HStack(spacing: 12) {
                if cutting {
                    Text(Format.size(store.outcome.removed.total)).font(Theme.title(22)).foregroundStyle(Theme.leaf)
                        .contentTransition(.numericText())
                    Text(L("Removed \(store.outcome.removed.count) of \(store.progress.total)",
                           "ลบแล้ว \(store.outcome.removed.count) จาก \(store.progress.total) อัน")).monospacedDigit()
                } else if store.chosen.isEmpty {
                    Text(L("Tick the worktrees you want to remove", "ติ๊กเลือก worktree ที่อยากลบ")).foregroundStyle(Theme.soft)
                } else {
                    Text(Format.size(store.chosen.total)).font(Theme.title(22)).foregroundStyle(Theme.cut).contentTransition(.numericText())
                    Text(L("\(store.chosen.count) selected", "เลือกไว้ \(store.chosen.count) อัน")).monospacedDigit()
                    Button(L("Clear", "ล้างที่เลือก")) { store.picked = [] }.buttonStyle(.plain).underline().foregroundStyle(Theme.soft)
                }
                Spacer()
                Text(L("\(Format.size(store.free)) free", "เครื่องว่าง \(Format.size(store.free))")).foregroundStyle(Theme.soft)
                if cutting {
                    Button(L("Stop after this one", "หยุดหลังอันนี้")) { store.stopRemoving() }.buttonStyle(QuietButton())
                } else {
                    Button { store.confirm() } label: { Label(L("Remove…", "ลบ…"), systemImage: "scissors") }
                        .buttonStyle(PillButton(color: Theme.red)).disabled(store.chosen.isEmpty)
                }
            }
            .padding(.horizontal, 18).frame(height: 60).background(Theme.paper)
            .animation(still ? nil : .snappy(duration: 0.25), value: store.picked)
            .animation(still ? nil : .snappy(duration: 0.25), value: store.outcome.removed.count)
        }
        .background(Theme.sheet)
    }
    private var groups: [Verdict] { [.safe, .review, .keep].filter { !store.visible($0).isEmpty } }
}

struct GroupHeader: View {
    @Environment(\.colorScheme) private var scheme
    @EnvironmentObject var store: Store
    let verdict: Verdict
    let items: [Worktree]
    var body: some View {
        let left = items.filter { !store.snipped.contains($0.id) }
        let all = items.allSatisfy { store.picked.contains($0.id) }
        HStack(spacing: 10) {
            Art.image(verdict.picture).resizable().scaledToFit().frame(width: 40, height: 40)
                .brightness(scheme == .dark ? 0.18 : 0).accessibilityHidden(true)
            Text(verdict.label).font(Theme.title(17)).foregroundStyle(verdict.color)
            Text(L("\(left.count), \(Format.size(left.total))", "\(left.count) อัน \(Format.size(left.total))")).fontWeight(.medium).monospacedDigit()
            Text(verdict.hint).font(Theme.text(12)).foregroundStyle(Theme.soft).lineLimit(1)
            Spacer()
            if verdict != .keep, store.screen == .list {
                Button(all ? L("Select none", "ไม่เลือกเลย") : L("Select all", "เลือกทั้งหมด")) { store.setAll(items, !all) }
                    .buttonStyle(QuietButton())
            }
        }
        .padding(.leading, 12).padding(.trailing, 16).padding(.vertical, 6)
        .background(Theme.paper)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 1) }
    }
}

struct Row: View {
    @EnvironmentObject var store: Store
    @State private var hovering = false
    let tree: Worktree
    var body: some View {
        let open = store.expanded == tree.id
        let on = store.picked.contains(tree.id)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                if tree.verdict == .keep {
                    Image(systemName: "lock.fill").foregroundStyle(Theme.leaf.opacity(0.75)).frame(width: 20)
                        .accessibilityLabel(tree.verdict.label)
                } else {
                    Toggle(tree.title, isOn: Binding(get: { on }, set: { _ in store.toggle(tree) }))
                        .toggleStyle(CutCheckbox()).labelsHidden().frame(width: 20)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(tree.title).font(Theme.text(14, .medium)).lineLimit(1).truncationMode(.middle)
                    if let error = store.failure(tree) {
                        Text(error.text).font(Theme.text(12)).foregroundStyle(Theme.cut).lineLimit(1).help(error.text)
                    } else {
                        Text(([tree.repoName] + tree.reasons.map(\.text)).joined(separator: ", "))
                            .font(Theme.text(12)).foregroundStyle(Theme.soft).lineLimit(1)
                    }
                }
                Spacer(minLength: 8)
                if tree.creator != .unknown { Chip(creator: tree.creator) }
                VStack(alignment: .trailing, spacing: 4) {
                    Text(Format.size(tree.sizes.total)).fontWeight(.medium).monospacedDigit()
                    Capsule().fill(on ? Theme.cut : tree.verdict.color.opacity(0.55)) // size next to the biggest one
                        .frame(width: max(3, 60 * CGFloat(tree.sizes.total) / CGFloat(max(1, store.biggest))), height: 3)
                }
                .frame(width: 66, alignment: .trailing)
                Button(open ? L("Hide details", "ซ่อนรายละเอียด") : L("Show details", "ดูรายละเอียด"),
                       systemImage: open ? "chevron.up" : "chevron.down") { store.expanded = open ? nil : tree.id }
                    .labelStyle(.iconOnly).buttonStyle(.borderless)
            }
            .padding(.horizontal, 16).padding(.vertical, 9)
            .contentShape(Rectangle())
            .onTapGesture {
                guard store.screen == .list else { return }
                if tree.verdict == .keep { store.expanded = open ? nil : tree.id } else { store.toggle(tree) }
            }
            if open { DetailView(tree: tree).padding(.leading, 50).padding(.trailing, 16).padding(.bottom, 14) }
            Rectangle().fill(Theme.line.opacity(0.7)).frame(height: 1)
        }
        .background(on ? Theme.cut.opacity(0.1) : hovering ? Theme.well.opacity(0.6) : .clear)
        .onHover { hovering = $0 }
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
                    Text(tree.commitSubject + (tree.commitDate.map { ", " + Format.ago($0) } ?? ""))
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
                .buttonStyle(QuietButton())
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
            Text(name).foregroundStyle(Theme.soft)
            value().fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct SizeBar: View {
    let sizes: Sizes
    var body: some View {
        let parts: [(String, Int64, Color)] = [
            (L("packages", "แพ็กเกจ"), sizes.modules, Theme.dry),
            (L("build files", "ไฟล์ build"), sizes.build, Theme.yellow),
            (L("the rest", "อื่นๆ"), sizes.rest, Theme.soft),
        ].filter { $0.1 > 0 }
        VStack(alignment: .leading, spacing: 6) {
            Text(L("What takes the space: ", "อะไรกินพื้นที่: ") + Format.size(sizes.total)).font(Theme.text(12, .semibold))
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
            .font(Theme.text(11.5)).foregroundStyle(Theme.soft)
        }
    }
}

struct ConfirmView: View {
    @EnvironmentObject var store: Store
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L("Remove \(store.chosen.count) worktree\(store.chosen.count == 1 ? "" : "s")?", "ลบ worktree \(store.chosen.count) อัน?")).font(Theme.title(22))
            HStack(spacing: 10) {
                Leaves(grown: 1).frame(width: 34, height: 30).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("Branches and commits stay in the repo", "branch และ commit ยังอยู่ใน repo")).fontWeight(.semibold)
                    Text(store.checksDone
                         ? L("Each one was checked again just now. The folders are deleted for good, not moved to the Trash.",
                             "เช็กซ้ำทีละอันแล้ว ส่วนโฟลเดอร์จะถูกลบถาวร ไม่ลงถังขยะ")
                         : L("Checking each one again before removing…", "กำลังเช็กซ้ำทีละอันก่อนลบ…"))
                        .foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
                }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 9) { ForEach(store.chosen) { row($0) } }
                    .frame(maxWidth: .infinity, alignment: .leading).padding(10)
            }
            .frame(height: 260)
            .background(Theme.well, in: RoundedRectangle(cornerRadius: 8))
            HStack {
                Spacer()
                Button(L("Cancel", "ยกเลิก"), role: .cancel) { store.cancelConfirm() }.buttonStyle(QuietButton()).keyboardShortcut(.cancelAction)
                // No default shortcut on purpose: Return must not delete.
                Button(L("Remove \(store.ready.count), free \(Format.size(store.ready.total))",
                         "ลบ \(store.ready.count) อัน คืน \(Format.size(store.ready.total))"), role: .destructive) { store.removeConfirmed() }
                    .buttonStyle(PillButton(color: Theme.red))
                    .disabled(!store.checksDone || store.ready.isEmpty)
            }
        }
        .font(Theme.text(13)).padding(24).frame(width: 520).foregroundStyle(Theme.ink).background(Theme.paper)
    }

    private func row(_ tree: Worktree) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Group {
                switch store.checks[tree.id] ?? .waiting {
                case .waiting: Image(systemName: "circle.dotted").foregroundStyle(Theme.soft)
                case .ready: Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.leaf)
                case .changed, .gone: Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.yellow)
                }
            }
            .frame(width: 16)
            VStack(alignment: .leading, spacing: 2) {
                Text(tree.title).lineLimit(1).truncationMode(.middle)
                Text(note(tree)).font(Theme.text(11.5))
                    .foregroundStyle(tree.verdict == .review ? AnyShapeStyle(Theme.yellow) : AnyShapeStyle(Theme.soft))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Text(Format.size(tree.sizes.total)).monospacedDigit().foregroundStyle(Theme.soft)
        }
    }

    private func note(_ tree: Worktree) -> String {
        switch store.checks[tree.id] {
        case .changed: RemovalError.changed.text
        case .gone: RemovalError.gone.text
        default: ([tree.repoName] + tree.reasons.map(\.text)).joined(separator: ", ")
        }
    }
}
