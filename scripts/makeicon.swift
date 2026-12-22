// Renders the Ytype app icon set. Usage: swift scripts/makeicon.swift <outdir>
import AppKit

let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "build"
let iconset = "\(out)/AppIcon.iconset"
try? FileManager.default.createDirectory(atPath: iconset, withIntermediateDirectories: true)

func render(_ px: Int) -> Data {
    let s = CGFloat(px)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext

    let body = CGRect(x: s * 0.098, y: s * 0.098, width: s * 0.804, height: s * 0.804)
    let radius = body.width * 0.2237
    let squircle = NSBezierPath(roundedRect: body, xRadius: radius, yRadius: radius)

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.012), blur: s * 0.03, color: NSColor.black.withAlphaComponent(0.45).cgColor)
    NSColor(srgbRed: 0.05, green: 0.05, blue: 0.06, alpha: 1).setFill()
    squircle.fill()
    ctx.restoreGState()

    ctx.saveGState()
    squircle.addClip()
    NSGradient(colors: [NSColor(srgbRed: 0.105, green: 0.11, blue: 0.125, alpha: 1), NSColor(srgbRed: 0.03, green: 0.032, blue: 0.045, alpha: 1)])!
        .draw(in: body, angle: -90)
    // Cool glow rising from the bottom, so the waveform sits in light.
    NSGradient(colors: [NSColor(srgbRed: 0.34, green: 0.76, blue: 1, alpha: 0.30), NSColor(srgbRed: 0.34, green: 0.76, blue: 1, alpha: 0)])!
        .draw(fromCenter: NSPoint(x: body.midX, y: body.minY - body.height * 0.05), radius: 0,
              toCenter: NSPoint(x: body.midX, y: body.minY - body.height * 0.05), radius: body.width * 0.75, options: [])
    NSGradient(colors: [NSColor.white.withAlphaComponent(0.10), NSColor.white.withAlphaComponent(0)])!
        .draw(in: CGRect(x: body.minX, y: body.midY, width: body.width, height: body.height / 2), angle: -90)

    // A bold, geometric Y. The stem is a voice: it carries a little waveform to the right.
    let w = body.width
    let lw = w * 0.115
    let cx = body.midX, cy = body.midY
    let tl = CGPoint(x: cx - w * 0.215, y: cy + w * 0.255)
    let tr = CGPoint(x: cx + w * 0.215, y: cy + w * 0.255)
    let junction = CGPoint(x: cx, y: cy + w * 0.02)
    let bottom = CGPoint(x: cx, y: cy - w * 0.285)
    let y = CGMutablePath()
    y.move(to: tl); y.addLine(to: junction); y.addLine(to: tr)
    y.move(to: junction); y.addLine(to: bottom)
    let stroked = y.copy(strokingWithWidth: lw, lineCap: .round, lineJoin: .round, miterLimit: 10)

    let blue = NSColor(srgbRed: 0.34, green: 0.76, blue: 1, alpha: 1)
    let violet = NSColor(srgbRed: 0.55, green: 0.42, blue: 1, alpha: 1)

    // Glow, then the letter filled with a white-to-blue-to-violet gradient.
    ctx.saveGState()
    ctx.setShadow(offset: .zero, blur: s * 0.05, color: blue.withAlphaComponent(0.6).cgColor)
    ctx.addPath(stroked); NSColor.white.setFill(); ctx.fillPath()
    ctx.restoreGState()
    ctx.saveGState()
    ctx.addPath(stroked); ctx.clip()
    let grad = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
                          colors: [NSColor.white.cgColor, blue.cgColor, violet.cgColor] as CFArray, locations: [0, 0.55, 1])!
    ctx.drawLinearGradient(grad, start: CGPoint(x: cx - w * 0.25, y: cy + w * 0.3), end: CGPoint(x: cx + w * 0.22, y: cy - w * 0.3), options: [])
    ctx.restoreGState()

    // Voice ticks beside the stem.
    let ticks: [(CGFloat, CGFloat)] = [(0.085, 0.10), (0.17, 0.2), (0.255, 0.12)]
    for (dx, h) in ticks {
        let tw = lw * 0.42
        let r = CGRect(x: bottom.x + w * dx, y: bottom.y + w * 0.02 - w * h / 2 + w * 0.06, width: tw, height: w * h)
        ctx.saveGState()
        ctx.setShadow(offset: .zero, blur: s * 0.02, color: blue.withAlphaComponent(0.5).cgColor)
        blue.withAlphaComponent(0.9 - dx * 1.2).setFill()
        NSBezierPath(roundedRect: r, xRadius: tw / 2, yRadius: tw / 2).fill()
        ctx.restoreGState()
    }
    ctx.restoreGState()

    // Gradient hairline around the plate.
    ctx.saveGState()
    squircle.addClip()
    let rim = NSBezierPath(roundedRect: body.insetBy(dx: s * 0.002, dy: s * 0.002), xRadius: radius, yRadius: radius)
    rim.lineWidth = s * 0.004
    NSColor.white.withAlphaComponent(0.20).setStroke()
    rim.stroke()
    ctx.restoreGState()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let sizes: [(String, Int)] = [("16x16", 16), ("16x16@2x", 32), ("32x32", 32), ("32x32@2x", 64), ("128x128", 128),
                              ("128x128@2x", 256), ("256x256", 256), ("256x256@2x", 512), ("512x512", 512), ("512x512@2x", 1024)]
for (name, px) in sizes { try render(px).write(to: URL(fileURLWithPath: "\(iconset)/icon_\(name).png")) }
try render(1024).write(to: URL(fileURLWithPath: "\(out)/icon-1024.png"))
print("icon set → \(iconset)")
