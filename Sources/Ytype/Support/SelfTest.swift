#if DEBUG
import AVFoundation
import Foundation
import SwiftUI

/// `Ytype --selftest`: synthesises speech with the system voice, pushes it through the real
/// Parakeet pipeline in microphone-sized chunks, and checks the transcript.
enum SelfTest {
    static var failures = 0

    static func check(_ name: String, _ ok: Bool, _ detail: String = "") {
        print("\(ok ? "PASS" : "FAIL")  \(name)\(detail.isEmpty ? "" : "  [\(detail)]")")
        if !ok { failures += 1 }
    }

    static func run() async {
        await ParakeetEngine.shared.prepare()
        check("Parakeet model loads", ParakeetEngine.shared.isReady, "\(ParakeetEngine.shared.status)")
        guard ParakeetEngine.shared.isReady else { return }

        let phrase = "Meet me at the station at nine thirty tomorrow morning"
        for (label, gain) in [("normal level", Float(1)), ("quiet mic (peak ~0.02)", Float(0.03))] {
            guard let buffers = synth(phrase, gain: gain) else { check("synthesise speech", false); return }
            let engine = ParakeetEngine.shared
            do { try await engine.start(inputFormat: buffers[0].format) } catch { check("engine start", false, "\(error)"); return }
            for b in buffers { engine.feed(b) }
            let text = await engine.finish().lowercased()
            let wanted = ["station", "nine", "tomorrow", "morning"]
            let hits = wanted.filter { text.contains($0) }.count
            check("transcribes \(label)", hits >= 3, "\"\(text)\"")
        }

        // Silence must not produce text.
        let engine = ParakeetEngine.shared
        let silent = AVAudioPCMBuffer(pcmFormat: AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1)!, frameCapacity: 48_000)!
        silent.frameLength = 48_000
        try? await engine.start(inputFormat: silent.format)
        engine.feed(silent)
        let empty = await engine.finish()
        check("silence yields no text", empty.isEmpty, "\"\(empty)\"")

        // A too-short blip is ignored.
        try? await engine.start(inputFormat: silent.format)
        let blip = AVAudioPCMBuffer(pcmFormat: silent.format, frameCapacity: 2_000)!
        blip.frameLength = 2_000
        engine.feed(blip)
        check("very short audio is ignored", await engine.finish().isEmpty)
    }

    /// Renders speech via `say` and returns 2048-frame buffers, like AVAudioEngine's tap.
    private static func synth(_ text: String, gain: Float) -> [AVAudioPCMBuffer]? {
        let url = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("ytype-selftest.aiff")
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/say")
        p.arguments = ["-o", url.path, text]
        guard (try? p.run()) != nil else { return nil }
        p.waitUntilExit()
        guard let file = try? AVAudioFile(forReading: url),
              let all = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)) else { return nil }
        try? file.read(into: all)
        if let ch = all.floatChannelData {
            for c in 0..<Int(all.format.channelCount) { for i in 0..<Int(all.frameLength) { ch[c][i] *= gain } }
        }
        var out: [AVAudioPCMBuffer] = []
        var start: AVAudioFramePosition = 0
        while start < AVAudioFramePosition(all.frameLength) {
            let n = AVAudioFrameCount(min(2048, Int(all.frameLength) - Int(start)))
            guard let b = AVAudioPCMBuffer(pcmFormat: all.format, frameCapacity: n) else { break }
            b.frameLength = n
            for c in 0..<Int(all.format.channelCount) {
                b.floatChannelData![c].update(from: all.floatChannelData![c] + Int(start), count: Int(n))
            }
            out.append(b)
            start += AVAudioFramePosition(n)
        }
        return out.isEmpty ? nil : out
    }
}

extension SelfTest {
    /// `Ytype --snapshot <dir>`: renders the onboarding window and the dictation pill to PNGs for the README.
    @MainActor static func snapshots(to dir: String) {
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        _ = NSApplication.shared
        if let icon = NSImage(contentsOfFile: "build/icon-1024.png") { NSApp.applicationIconImage = icon }
        func png(_ view: NSView, _ path: String) {
            view.layoutSubtreeIfNeeded()
            guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
            view.cacheDisplay(in: view.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
        }
        let host = NSHostingView(rootView: OnboardingView {})
        host.frame = NSRect(x: 0, y: 0, width: 480, height: 560)
        let w = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        w.contentView = host
        w.orderFront(nil)
        RunLoop.current.run(until: Date().addingTimeInterval(0.8))
        png(host, dir + "/onboarding.png")

        let wave = WaveformView(frame: NSRect(x: 78, y: 28, width: 104, height: 34))
        wave.demoLevels([0.05, 0.12, 0.3, 0.55, 0.8, 0.5, 0.9, 0.65, 0.35, 0.7, 0.45, 0.25, 0.4])
        let plate = NSView(frame: NSRect(x: 0, y: 0, width: 260, height: 90))
        plate.wantsLayer = true
        plate.layer?.backgroundColor = NSColor(hex: 0x07080a).cgColor
        plate.addSubview(wave)
        png(plate, dir + "/pill.png")
    }
}
#endif
