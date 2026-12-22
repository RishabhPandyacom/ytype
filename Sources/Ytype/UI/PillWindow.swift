import AppKit

/// The floating capsule shown at the bottom-center of the screen while
/// dictating: a dark pill with a live scrolling waveform, like a premium dictation tool's.
@MainActor
final class PillWindowController {
    enum Mode { case listening, processing }

    private var panel: NSPanel?
    private var waveView: WaveformView?
    private let pillSize = NSSize(width: 104, height: 34)

    func show(mode: Mode) {
        let panel = ensurePanel()
        waveView?.mode = mode
        guard let screen = screenUnderMouse() else { return }
        let frame = screen.visibleFrame
        let origin = NSPoint(x: frame.midX - pillSize.width / 2, y: frame.minY + 18)

        if !panel.isVisible {
            panel.setFrameOrigin(NSPoint(x: origin.x, y: origin.y - 8))
            panel.alphaValue = 0
            panel.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.18
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                panel.animator().alphaValue = 1
                panel.animator().setFrame(NSRect(origin: origin, size: pillSize), display: true)
            }
            waveView?.startAnimating()
        } else {
            panel.setFrameOrigin(origin)
        }
    }

    func updateLevel(_ level: Float) {
        waveView?.pushLevel(level)
    }

    func hide() {
        guard let panel, panel.isVisible else { return }
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.18
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            Task { @MainActor in
                self?.panel?.orderOut(nil)
                self?.waveView?.stopAnimating()
            }
        })
    }

    private func ensurePanel() -> NSPanel {
        if let panel { return panel }
        let panel = NSPanel(contentRect: NSRect(origin: .zero, size: pillSize),
                            styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered,
                            defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .statusBar
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

        let wave = WaveformView(frame: NSRect(origin: .zero, size: pillSize))
        panel.contentView = wave
        waveView = wave
        self.panel = panel
        return panel
    }

    private func screenUnderMouse() -> NSScreen? {
        let mouse = NSEvent.mouseLocation
        return NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
    }
}

/// Dark capsule with animated white bars. In `.listening` mode the bars are a
/// scrolling history of mic levels; in `.processing` mode they show a gentle
/// traveling wave.
final class WaveformView: NSView {
    var mode: PillWindowController.Mode = .listening

    private let barCount = 13
    private let barWidth: CGFloat = 3
    private let barGap: CGFloat = 2.5
    private var history: [CGFloat]
    private var smoothed: CGFloat = 0
    private var phase: CGFloat = 0
    private var timer: Timer?
    private var lastScroll = CFAbsoluteTimeGetCurrent()

    override init(frame: NSRect) {
        history = Array(repeating: 0, count: barCount)
        super.init(frame: frame)
        wantsLayer = true
    }

    required init?(coder: NSCoder) { fatalError() }

#if DEBUG
    func demoLevels(_ levels: [CGFloat]) { history = levels }
#endif

    func pushLevel(_ raw: Float) {
        // Perceptual curve + fast attack / slow decay.
        let target = min(1, pow(CGFloat(raw) * 9, 0.75))
        let rate: CGFloat = target > smoothed ? 0.6 : 0.15
        smoothed += (target - smoothed) * rate
    }

    func startAnimating() {
        stopAnimating()
        history = Array(repeating: 0, count: barCount)
        smoothed = 0
        let t = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            self?.tick()
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stopAnimating() {
        timer?.invalidate()
        timer = nil
    }

    private func tick() {
        phase += 0.16
        let now = CFAbsoluteTimeGetCurrent()
        if mode == .listening, now - lastScroll >= 0.05 {
            lastScroll = now
            history.removeFirst()
            history.append(smoothed)
        }
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let rect = bounds.insetBy(dx: 1, dy: 1)
        let capsule = NSBezierPath(roundedRect: rect, xRadius: rect.height / 2, yRadius: rect.height / 2)

        // Smoked glass body with a soft top sheen.
        NSColor(hex: 0x0b0c0e, alpha: 0.86).setFill()
        capsule.fill()
        ctx.saveGState()
        capsule.addClip()
        NSGradient(colors: [NSColor.white.withAlphaComponent(0.13), NSColor.white.withAlphaComponent(0)])?
            .draw(in: NSRect(x: rect.minX, y: rect.midY, width: rect.width, height: rect.height / 2), angle: 90)
        ctx.restoreGState()

        // Gradient hairline: bright at the top-left, blue at the bottom-right.
        ctx.saveGState()
        ctx.addPath(CGPath(roundedRect: rect, cornerWidth: rect.height / 2, cornerHeight: rect.height / 2, transform: nil))
        ctx.setLineWidth(1)
        ctx.replacePathWithStrokedPath()
        ctx.clip()
        NSGradient(colors: [NSColor.white.withAlphaComponent(0.5), NSColor.white.withAlphaComponent(0.08), Palette.accent.withAlphaComponent(0.7)])?
            .draw(in: bounds, angle: -35)
        ctx.restoreGState()

        let totalWidth = CGFloat(barCount) * barWidth + CGFloat(barCount - 1) * barGap
        var x = (bounds.width - totalWidth) / 2
        let midY = bounds.midY
        let minH: CGFloat = 3
        let maxH: CGFloat = bounds.height - 14

        for i in 0..<barCount {
            let amplitude: CGFloat
            switch mode {
            case .listening:
                // Newest sample on the right; slight shimmer so it never looks frozen.
                let wobble = 0.08 * (0.5 + 0.5 * sin(phase * 1.4 + CGFloat(i)))
                amplitude = min(1, history[i] + wobble * history[i])
            case .processing:
                amplitude = 0.3 + 0.25 * sin(phase * 1.8 + CGFloat(i) * 0.75)
            }
            let h = max(minH, minH + (maxH - minH) * amplitude)
            let bar = NSRect(x: x, y: midY - h / 2, width: barWidth, height: h)
            let path = NSBezierPath(roundedRect: bar, xRadius: barWidth / 2, yRadius: barWidth / 2)
            // Colour follows the bar's position: white on the left drifting to blue-violet on the right.
            let t = CGFloat(i) / CGFloat(barCount - 1)
            let color = NSColor.white.blended(withFraction: t * 0.7, of: Palette.accent) ?? .white
            color.setFill()
            path.fill()
            x += barWidth + barGap
        }
    }
}
