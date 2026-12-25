import AppKit
import CoreText
import SwiftUI

/// Plain paper, one typeface, and a logo that is alive.
/// Red always means cutting, brown is a dry twig that can go, green is growing work that stays.
enum Theme {
    static let paper = dynamic(0xFBF6EA, 0x15243A)
    static let sheet = dynamic(0xFDFCF8, 0x101C2D)
    static let ink = dynamic(0x0F2438, 0xF3EBDB)
    static let soft = dynamic(0x5B6875, 0xA3B0C0)
    static let line = dynamic(0xE7DFCE, 0x26374E)
    static let well = dynamic(0xF1E9D7, 0x1D2F48)
    static let red = Color(hex: 0xC4281C)
    static let cut = dynamic(0xC4281C, 0xE4574A)
    static let dry = dynamic(0x8A5A34, 0xCB9668)
    static let yellow = dynamic(0xB67A06, 0xEDB83F)
    static let leaf = dynamic(0x2C6A2D, 0x86CC74)

    /// Fill for the green button; white text stays readable in both looks.
    static let grow = dynamic(0x2C6A2F, 0x2F7A3A)

    /// Anuphan everywhere. It draws small, so sizes are nudged up to match the system font.
    static func text(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font { .custom("Anuphan", size: size * 1.04).weight(weight) }
    static func title(_ size: CGFloat) -> Font { text(size, .semibold) }

    private static func dynamic(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { look in
            NSColor(Color(hex: look.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light))
        })
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
    }
}

/// Pictures and the typeface from Resources/Art.
@MainActor
enum Art {
    private static var cache: [String: NSImage] = [:]

    static func image(_ file: String) -> Image {
        if let hit = cache[file] { return Image(nsImage: hit) }
        let image = url(file).flatMap { NSImage(contentsOf: $0) } ?? NSImage()
        cache[file] = image
        return Image(nsImage: image)
    }

    static func registerFont() {
        if let url = url("Anuphan.ttf") { CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil) }
    }

    private static func url(_ file: String) -> URL? {
        if let url = Bundle.main.url(forResource: file, withExtension: nil, subdirectory: "Art") { return url }
        #if DEBUG
        let local = URL(fileURLWithPath: "Resources/Art/" + file) // running the bare binary from the repo
        if FileManager.default.fileExists(atPath: local.path) { return local }
        #endif
        return nil
    }
}

/// A strip of the same sky, behind the list's toolbar.
struct Sky: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        GeometryReader { geo in
            Art.image(scheme == .dark ? "sky-night.heic" : "sky.heic").resizable().scaledToFill()
                .frame(width: geo.size.width, height: geo.size.height, alignment: .trailing).clipped()
        }
        .accessibilityHidden(true)
    }
}

struct PillButton: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    var color: Color = Theme.grow
    var wide = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.text(14, .semibold)).foregroundStyle(.white)
            .padding(.horizontal, 20).padding(.vertical, 9)
            .frame(maxWidth: wide ? .infinity : nil)
            .background(color, in: Capsule())
            .brightness(configuration.isPressed ? -0.08 : 0)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .opacity(enabled ? 1 : 0.35)
            .contentShape(Capsule())
    }
}

struct QuietButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.text(13, .medium)).foregroundStyle(Theme.ink)
            .padding(.horizontal, 13).padding(.vertical, 7)
            .background(Theme.paper, in: Capsule())
            .overlay { Capsule().strokeBorder(Theme.line) }
            .opacity(configuration.isPressed ? 0.7 : 1)
            .contentShape(Capsule())
    }
}

struct CutCheckbox: ToggleStyle {
    @Environment(\.accessibilityReduceMotion) private var still
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            RoundedRectangle(cornerRadius: 5)
                .fill(configuration.isOn ? AnyShapeStyle(Theme.red) : AnyShapeStyle(Theme.sheet))
                .overlay {
                    if configuration.isOn {
                        Image(systemName: "checkmark").font(.system(size: 10, weight: .heavy)).foregroundStyle(.white)
                            .transition(still ? .opacity : .scale(scale: 0.2).combined(with: .opacity))
                    } else { RoundedRectangle(cornerRadius: 5).strokeBorder(Theme.soft.opacity(0.7)) }
                }
                .frame(width: 18, height: 18)
                .animation(.spring(duration: 0.2, bounce: 0.35), value: configuration.isOn)
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
    }
}
