import AppKit
import SwiftUI
import PrunebitCore

// Things that move. They only move because of something the user did or something that really happened.

/// The two leaves on the "i" of the logo. `grown` runs from 0 (bare) to 1; the big leaf opens first.
struct Leaves: View, Animatable {
    var grown: Double
    var small: Double
    nonisolated var animatableData: AnimatablePair<Double, Double> {
        get { .init(grown, small) }
        set { grown = newValue.first; small = newValue.second }
    }

    init(grown: Double) { self.grown = min(1, grown * 1.5); small = min(1, max(0, grown * 1.5 - 0.5)) }
    init(big: Double, small: Double) { grown = big; self.small = small }

    /// Where the leaves sit in the logo's own coordinates.
    static let box = CGRect(x: 402, y: -10, width: 74, height: 58)

    var body: some View {
        Canvas { context, size in
            let scale = min(size.width / Self.box.width, size.height / Self.box.height)
            context.scaleBy(x: scale, y: scale)
            context.translateBy(x: -Self.box.minX, y: -Self.box.minY)
            draw(Self.big, grown, turn: -50, Color(hex: 0x9AD83A), context)
            draw(Self.little, small, turn: 50, Color(hex: 0xC4EC68), context)
        }
    }

    private func draw(_ leaf: Path, _ grown: Double, turn: Double, _ color: Color, _ context: GraphicsContext) {
        guard grown > 0.01 else { return }
        var c = context
        c.translateBy(x: 437, y: 46)
        c.rotate(by: .degrees((1 - grown) * turn))
        c.scaleBy(x: grown, y: grown)
        c.translateBy(x: -437, y: -46)
        c.fill(leaf, with: .color(color))
    }

    private static let big = Path { p in
        p.move(to: .init(x: 438, y: 45))
        p.addCurve(to: .init(x: 471, y: -8), control1: .init(x: 462, y: 51.1), control2: .init(x: 482.1, y: 26.9))
        p.addCurve(to: .init(x: 438, y: 45), control1: .init(x: 450.1, y: -0.4), control2: .init(x: 424.3, y: 18.1))
    }
    private static let little = Path { p in
        p.move(to: .init(x: 436, y: 46))
        p.addCurve(to: .init(x: 405, y: 10), control1: .init(x: 445.1, y: 30.6), control2: .init(x: 428.4, y: 13.6))
        p.addCurve(to: .init(x: 436, y: 46), control1: .init(x: 402.7, y: 29.5), control2: .init(x: 414.2, y: 49.1))
    }
}

/// A piece of the logo with live leaves on it. `view` is the picture's viewBox.
struct Sprouting: View {
    @Environment(\.colorScheme) private var scheme
    let picture: String
    let view: CGRect
    let width: CGFloat
    let leaves: Leaves

    static func logo(width: CGFloat, grown: Double) -> Sprouting {
        .init(picture: "word", view: CGRect(x: 0, y: -12, width: 498, height: 116), width: width, leaves: Leaves(grown: grown))
    }
    static func stump(width: CGFloat, leaves: Leaves) -> Sprouting {
        .init(picture: "stump", view: CGRect(x: 398, y: -12, width: 80, height: 114), width: width, leaves: leaves)
    }

    var body: some View {
        let k = width / view.width
        Art.image(picture + (scheme == .dark ? "-night.svg" : ".svg")).resizable()
            .frame(width: width, height: view.height * k)
            .overlay(alignment: .topLeading) {
                leaves.frame(width: Leaves.box.width * k, height: Leaves.box.height * k)
                    .offset(x: (Leaves.box.minX - view.minX) * k, y: (Leaves.box.minY - view.minY) * k)
            }
    }
}

/// A size that counts up from zero.
struct CountUp: View, Animatable {
    var bytes: Double
    nonisolated var animatableData: Double { get { bytes } set { bytes = newValue } }
    var body: some View { Text(Format.size(Int64(bytes))).monospacedDigit() }
}

/// Pruning shears, blades up. `open` is the angle of each half.
struct Shears: View, Animatable {
    var open: Double
    nonisolated var animatableData: Double { get { open } set { open = newValue } }

    var body: some View {
        Canvas { context, size in
            context.translateBy(x: size.width / 2, y: size.height / 2)
            context.rotate(by: .degrees(12))
            for (blade, handle, side) in [(Self.hook, Self.grip, -1.0), (Self.blade, Self.grip, 1.0)] {
                var c = context
                c.rotate(by: .degrees(open * side))
                c.fill(blade, with: .color(Color(hex: side < 0 ? 0x8D9AA5 : 0xC3CCD3)))
                if side > 0 { c.scaleBy(x: -1, y: 1) }
                c.fill(handle, with: .color(Color(hex: side < 0 ? 0xC4281C : 0xA92017)))
            }
            context.fill(Path(ellipseIn: CGRect(x: -3.5, y: -3.5, width: 7, height: 7)), with: .color(Color(hex: 0x12283D)))
        }
        .frame(width: 60, height: 88)
        .allowsHitTesting(false).accessibilityHidden(true)
    }

    private static let hook = Path { p in
        p.move(to: .init(x: -3, y: 4))
        p.addCurve(to: .init(x: 2, y: -38), control1: .init(x: -9, y: -10), control2: .init(x: -7, y: -28))
        p.addCurve(to: .init(x: 4, y: 4), control1: .init(x: 6, y: -24), control2: .init(x: 6, y: -10))
        p.closeSubpath()
    }
    private static let blade = Path { p in
        p.move(to: .init(x: 3, y: 4))
        p.addCurve(to: .init(x: 1, y: -33), control1: .init(x: 8, y: -8), control2: .init(x: 7, y: -22))
        p.addCurve(to: .init(x: -4, y: 4), control1: .init(x: -4, y: -22), control2: .init(x: -6, y: -8))
        p.closeSubpath()
    }
    private static let grip = Path { p in
        p.move(to: .init(x: -3, y: 2))
        p.addLine(to: .init(x: 4, y: 2))
        p.addCurve(to: .init(x: 12, y: 38), control1: .init(x: 6, y: 14), control2: .init(x: 13, y: 22))
        p.addQuadCurve(to: .init(x: 5, y: 38), control: .init(x: 8, y: 42))
        p.addCurve(to: .init(x: -3, y: 2), control1: .init(x: 5, y: 24), control2: .init(x: -3, y: 16))
    }
}

/// One side of the slanted cut near the left end of a row.
private struct Side: Shape {
    let stub: Bool
    func path(in r: CGRect) -> Path {
        Path { p in
            let top = CGPoint(x: 46, y: r.minY), bottom = CGPoint(x: 39, y: r.maxY)
            p.move(to: top)
            p.addLine(to: bottom)
            p.addLine(to: .init(x: stub ? r.minX : r.maxX, y: r.maxY))
            p.addLine(to: .init(x: stub ? r.minX : r.maxX, y: r.minY))
            p.closeSubpath()
        }
    }
}

/// Hangs for a moment, then drops. `time` runs evenly from 0 to 1.
private struct Falling: ViewModifier, Animatable {
    var time: Double
    nonisolated var animatableData: Double { get { time } set { time = newValue } }
    func body(content: Content) -> some View {
        let drop = pow(time, 2.3)
        content
            .rotationEffect(.degrees(drop * 8 + time * 1.2), anchor: .init(x: 0.2, y: 0.5))
            .offset(x: time * 22, y: drop * 400 + time * 14)
            .opacity(1 - max(0, time - 0.35) / 0.65)
    }
}

/// A row that waits under open shears while git works, and is cut off only once git has really removed it.
struct CutRow: View {
    @Environment(\.accessibilityReduceMotion) private var still
    @EnvironmentObject var store: Store
    let tree: Worktree
    let order: Int
    @State private var fall = 0.0
    @State private var bud = 0.0
    @State private var closed = false
    @State private var arrived: Bool?

    var body: some View {
        let cut = store.snipped.contains(tree.id), now = store.removingNow?.id == tree.id
        // Rows come in one after another, but only right after a scan, never while scrolling.
        let here = arrived ?? !(store.screen == .list && (store.scannedAt.map { Date().timeIntervalSince($0) < 0.5 } ?? false))
        ZStack(alignment: .topLeading) {
            if cut && !still {
                Row(tree: tree).background(Theme.sheet).clipShape(Side(stub: false)).compositingGroup()
                    .shadow(color: .black.opacity(0.22), radius: 7, y: 5)
                    .modifier(Falling(time: fall))
                Leaves(grown: bud).frame(width: 25, height: 20).offset(x: 13, y: 17)
                    .opacity(closed ? 0 : 1)
            } else {
                Row(tree: tree).opacity(cut ? 0 : 1)
            }
        }
        .overlay(alignment: .topLeading) {
            if !still {
                Shears(open: cut ? 0 : 24).opacity(now && !closed && bud < 0.5 ? 1 : 0).offset(x: 13, y: -14)
                    .animation(.easeIn(duration: 0.08), value: cut)
                    .animation(.easeOut(duration: 0.15), value: now)
            }
        }
        .frame(height: closed ? 0 : nil, alignment: .top)
        .opacity(here ? 1 : 0).offset(y: here || still ? 0 : 12)
        .onAppear {
            guard !here else { arrived = true; return }
            arrived = false
            withAnimation(.easeOut(duration: 0.24).delay(still ? 0 : 0.06 + Double(min(order, 12)) * 0.02)) { arrived = true }
        }
        .onChange(of: cut) { _, cut in
            guard cut else { return }
            withAnimation(.linear(duration: 0.6)) { fall = 1 }
            withAnimation(.spring(duration: 0.26, bounce: 0.4)) { bud = 1 }
            withAnimation(.easeOut(duration: 0.2).delay(still ? 0.1 : 0.32)) { closed = true }
        }
        .accessibilityHidden(cut)
    }
}

/// Grows the window for the list and shrinks it back for the small screens, around the same centre.
struct WindowSizer: NSViewRepresentable {
    @Environment(\.accessibilityReduceMotion) private var still
    let big: Bool

    @MainActor final class Holder: NSView {
        var big = false
        var bigSize = NSSize(width: 860, height: 680)
        override func viewDidMoveToWindow() { if window != nil { DispatchQueue.main.async { self.fit(animated: false) } } }

        func fit(animated: Bool) {
            guard let window, !window.styleMask.contains(.fullScreen), let screen = window.screen else { return }
            let room = screen.visibleFrame, old = window.frame
            let size = big ? bigSize : NSSize(width: 500, height: 520)
            var new = NSRect(x: old.midX - size.width / 2, y: old.midY - size.height / 2,
                             width: min(size.width, room.width), height: min(size.height, room.height)).integral
            new.origin.x = min(max(new.minX, room.minX), room.maxX - new.width)
            new.origin.y = min(max(new.minY, room.minY), room.maxY - new.height)
            guard new != old else { return }
            if !animated { window.setFrame(new, display: true); return }
            NSAnimationContext.runAnimationGroup {
                $0.duration = 0.34
                $0.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.8, 0.2, 1)
                window.animator().setFrame(new, display: true)
            }
        }
    }

    func makeNSView(context: Context) -> Holder { let v = Holder(); v.big = big; return v }
    func updateNSView(_ view: Holder, context: Context) {
        guard view.big != big else { return }
        if view.big, let size = view.window?.frame.size { view.bigSize = size } // keep the size the user gave the list
        view.big = big
        let animated = !still
        DispatchQueue.main.async { view.fit(animated: animated) }
    }
}
