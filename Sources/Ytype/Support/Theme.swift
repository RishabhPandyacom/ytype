import SwiftUI

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xff) / 255,
                  green: Double((hex >> 8) & 0xff) / 255,
                  blue: Double(hex & 0xff) / 255,
                  opacity: alpha)
    }
}

extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xff) / 255,
                  green: CGFloat((hex >> 8) & 0xff) / 255,
                  blue: CGFloat(hex & 0xff) / 255,
                  alpha: alpha)
    }
}

/// Design tokens, Raycast-derived: near-black canvas, hairlines, one white primary action,
/// with a glass layer for floating surfaces. See DESIGN.md.
enum UI {
    static let canvas = Color(hex: 0x07080a)
    static let surface = Color(hex: 0x0d0d0d)
    static let card = Color(hex: 0x141516)
    static let hairline = Color(hex: 0x242728)
    static let ink = Color(hex: 0xf4f4f6)
    static let body = Color(hex: 0xcdcdcd)
    static let mute = Color(hex: 0x9c9c9d)
    static let accent = Color(hex: 0x57c1ff)
    static let violet = Color(hex: 0x8b6bff)
    static let green = Color(hex: 0x59d499)
    static let amber = Color(hex: 0xffc533)
}

enum Palette {
    static let accent = NSColor(hex: 0x57c1ff)
    static let violet = NSColor(hex: 0x8b6bff)
}

struct VisualEffect: NSViewRepresentable {
    var material: NSVisualEffectView.Material
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = material
        v.blendingMode = .behindWindow
        v.state = .active
        v.appearance = NSAppearance(named: .darkAqua)
        return v
    }
    func updateNSView(_ v: NSVisualEffectView, context: Context) { v.material = material }
}

final class HoverState: ObservableObject {
    @Published var on = false
}
