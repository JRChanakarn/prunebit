import AppKit
import SwiftUI
import PrunebitCore

struct RootView: View {
    @Environment(\.accessibilityReduceMotion) private var still
    @EnvironmentObject var store: Store
    var body: some View {
        let list = store.screen == .list || store.screen == .removing
        ZStack {
            Theme.sheet
            if list {
                ListView().transition(.opacity)
            } else {
                GeometryReader { geo in
                    ScrollView {
                        Group { if store.screen == .summary { SummaryView() } else { StartView() } }
                            .frame(width: 388).padding(.top, 60).padding(.bottom, 26)
                            .frame(maxWidth: .infinity, minHeight: min(geo.size.height, 520))
                            .frame(minHeight: geo.size.height)
                    }
                    .scrollIndicators(.never).scrollBounceBehavior(.basedOnSize)
                }
                .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.18), value: list)
        .background { WindowSizer(big: list) }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
        .font(Theme.text(13)).foregroundStyle(Theme.ink)
        .sheet(isPresented: $store.confirming) { ConfirmView().environmentObject(store) }
    }
}

/// Also the scanning screen: the button turns into a count, and the logo's leaves grow back with the progress.
struct StartView: View {
    @Environment(\.accessibilityReduceMotion) private var still
    @EnvironmentObject var store: Store
    var body: some View {
        let scanning = store.screen == .scanning, p = store.progress
        VStack(spacing: 0) {
            Sprouting.logo(width: 214, grown: scanning && !still ? Double(p.done) / Double(max(1, p.total)) : 1)
                .animation(still ? nil : .easeOut(duration: 0.25), value: p.done)
                .accessibilityElement().accessibilityLabel("Prunebit")
            Text(L("Find leftover git worktrees, then pick which to remove", "หา git worktree ที่ค้างอยู่ แล้วเลือกเองว่าจะลบอันไหน"))
                .font(Theme.text(14)).foregroundStyle(Theme.soft).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true).padding(.top, 14).padding(.bottom, 26)
            folders.disabled(scanning)
            if scanning {
                Text(p.total > 0 ? L("Checked \(p.done) of \(p.total)", "ดูแล้ว \(p.done) จาก \(p.total) อัน") : L("Looking for worktrees…", "กำลังหา worktree…"))
                    .font(Theme.text(14.5, .semibold)).monospacedDigit().foregroundStyle(Theme.leaf)
                    .frame(maxWidth: .infinity).frame(height: 44).background(Theme.leaf.opacity(0.13), in: Capsule())
                    .padding(.top, 18)
            } else {
                Button { store.scan() } label: { Text(L("Scan", "สแกน")).font(Theme.text(14.5, .semibold)).frame(height: 26) }
                    .buttonStyle(PillButton(wide: true)).keyboardShortcut(.defaultAction)
                    .disabled(store.roots.isEmpty).padding(.top, 18)
            }
            Spacer(minLength: 22)
            daily.disabled(scanning)
        }
    }

    private var folders: some View {
        VStack(spacing: 0) {
            ForEach(store.roots, id: \.self) { root in
                HStack(spacing: 10) {
                    Image(systemName: "folder.fill").foregroundStyle(Theme.dry)
                    Text((root as NSString).abbreviatingWithTildeInPath).font(Theme.text(13.5, .medium))
                        .lineLimit(1).truncationMode(.middle).help(root)
                    Spacer()
                    Button(L("Don't scan this folder", "ไม่ต้องสแกนโฟลเดอร์นี้"), systemImage: "xmark") { store.removeFolder(root) }
                        .labelStyle(.iconOnly).buttonStyle(.borderless)
                }
                .padding(.horizontal, 16).frame(height: 44)
                Rectangle().fill(Theme.line).frame(height: 1)
            }
            Button { store.addFolder() } label: {
                Text(L("+ Add folder", "+ เพิ่มโฟลเดอร์")).font(Theme.text(13.5, .medium)).foregroundStyle(Theme.leaf)
                    .padding(.horizontal, 16).frame(maxWidth: .infinity, alignment: .leading).frame(height: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.line) }
    }

    private var daily: some View {
        VStack(spacing: 6) {
            HStack(spacing: 7) {
                Toggle(isOn: Binding(get: { store.daily }, set: { store.setDaily($0) })) { Text(L("Check daily", "เช็กให้ทุกวัน")) }
                    .toggleStyle(.switch).controlSize(.mini).tint(Theme.grow)
                if store.daily {
                    Text(L("and tell me at", "เตือนเมื่อลบได้"))
                    Picker("", selection: $store.threshold) { ForEach([1, 3, 5, 10, 20], id: \.self) { Text("\($0)").tag($0) } }
                        .labelsHidden().controlSize(.small).fixedSize()
                        .accessibilityLabel(L("Worktrees before notifying", "จำนวน worktree ก่อนแจ้งเตือน"))
                    Text(L("found", "อัน"))
                }
            }
            .foregroundStyle(Theme.soft)
            if let error = store.dailyError {
                Text(error).foregroundStyle(Theme.cut).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

struct SummaryView: View {
    @Environment(\.accessibilityReduceMotion) private var still
    @EnvironmentObject var store: Store
    @State private var copied = false
    @State private var big = 0.0
    @State private var small = 0.0
    @State private var shown = 0.0
    static let tip = "When your work in a git worktree is merged, remove it with `git worktree remove <path>` (never --force)."
    var body: some View {
        let count = store.outcome.removed.count, total = store.outcome.removed.total
        VStack(spacing: 0) {
            Sprouting.stump(width: 88, leaves: Leaves(big: big, small: small)).accessibilityHidden(true)
            CountUp(bytes: shown).font(Theme.title(44)).foregroundStyle(Theme.leaf).padding(.top, 14)
                .accessibilityLabel(Format.size(total))
            Text(count == 0 ? L("Nothing was removed", "ยังไม่ได้ลบอะไรเลย")
                 : L("from \(count) worktree\(count == 1 ? "" : "s"). Branches and commits are all still there.",
                     "ได้พื้นที่คืนจากการลบ \(count) อัน\nbranch และ commit ยังอยู่ครบ"))
                .font(Theme.text(14.5)).foregroundStyle(Theme.soft)
            if store.outcome.freed < total / 2 {
                Text(L("The Mac shows \(Format.size(store.outcome.freed)) back so far. macOS can take a while, and packages shared with other projects stay.",
                       "ตอนนี้เครื่องว่างเพิ่มแล้ว \(Format.size(store.outcome.freed)) macOS อาจใช้เวลาคืนพื้นที่ และแพ็กเกจที่ใช้ร่วมกับโปรเจ็คอื่นจะยังอยู่"))
                    .font(Theme.text(12)).foregroundStyle(Theme.soft).padding(.top, 8)
            }
            if !store.outcome.failed.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Rectangle().fill(Theme.line).frame(height: 1)
                    ForEach(store.outcome.failed, id: \.tree.id) { item in
                        VStack(alignment: .leading, spacing: 1) {
                            Text(item.tree.title).fontWeight(.medium).lineLimit(1).truncationMode(.middle)
                            Text(item.error.text).foregroundStyle(Theme.cut)
                        }
                    }
                }
                .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 16)
            }
            Spacer(minLength: 22)
            HStack(spacing: 8) {
                Text(L("So they don't pile up again", "ไม่ให้ค้างอีก")).foregroundStyle(Theme.soft)
                Button(copied ? L("Copied, paste it in CLAUDE.md", "คัดลอกแล้ว วางใน CLAUDE.md ได้เลย") : L("Copy a rule for your agents", "คัดลอกกฎให้ agent ลบเอง")) {
                    NSPasteboard.general.clearContents()
                    copied = NSPasteboard.general.setString(Self.tip, forType: .string)
                }
                .buttonStyle(QuietButton()).help(Self.tip)
            }
            .padding(.bottom, 14)
            Button { store.screen = .list } label: {
                Text(L("Back to the list", "กลับไปที่รายการ")).font(Theme.text(14.5, .semibold)).frame(height: 26)
            }
            .buttonStyle(PillButton(wide: true))
        }
        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: false)
        .onAppear {
            let grow = count > 0 ? 1.0 : 0
            guard !still else { big = grow; small = grow; shown = Double(total); return }
            withAnimation(.easeOut(duration: 0.65).delay(0.2)) { shown = Double(total) }
            withAnimation(.spring(duration: 0.5, bounce: 0.4).delay(0.3)) { big = grow }
            withAnimation(.spring(duration: 0.5, bounce: 0.4).delay(0.45)) { small = grow }
        }
    }
}
