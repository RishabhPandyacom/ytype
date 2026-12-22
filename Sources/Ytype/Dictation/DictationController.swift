import AppKit
import AVFoundation

/// Orchestrates a dictation session: mic capture -> transcription -> pill UI
/// -> text insertion.
@MainActor
final class DictationController {
    enum State { case idle, recording, processing }

    private(set) var state: State = .idle {
        didSet { onStateChange?(state) }
    }
    var onStateChange: ((State) -> Void)?
    /// Fired when text couldn't be typed because Accessibility is missing.
    var onInsertBlocked: (() -> Void)?

    init() {
        inserter.onInsertBlocked = { [weak self] in
            Task { @MainActor in self?.onInsertBlocked?() }
        }
    }

    private var engine: AVAudioEngine?
    private let appleEngine = Transcriber()
    private var activeEngine: SpeechEngine?
    private let pill = PillWindowController()

    /// Parakeet when its model is loaded, Apple's engine until then.
    private var preferredEngine: SpeechEngine {
        ParakeetEngine.shared.isReady ? ParakeetEngine.shared : appleEngine
    }

    var currentEngineName: String {
        ParakeetEngine.shared.isReady ? "Parakeet" : "Apple"
    }
    private let inserter = TextInserter()
    private var sessionID = 0
    private var peakLevel: Float = 0
    private let maxSessionSeconds: TimeInterval = 300

    var soundEffects: Bool { UserDefaults.standard.object(forKey: "soundEffects") as? Bool ?? true }
    var appendSpace: Bool { UserDefaults.standard.object(forKey: "appendSpace") as? Bool ?? true }

    func toggle() {
        switch state {
        case .idle: start()
        case .recording: stop()
        case .processing: break
        }
    }

    func stopIfRecording() {
        if state == .recording { stop() }
    }

    func start() {
        guard state == .idle else { return }
        guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else {
            AVCaptureDevice.requestAccess(for: .audio) { _ in }
            return
        }

        state = .recording
        sessionID += 1
        peakLevel = 0
        let id = sessionID
        pill.show(mode: .listening)
        playSound("Pop")

        let speech = preferredEngine
        activeEngine = speech

        Task {
            do {
                let engine = AVAudioEngine()
                self.engine = engine
                let inputFormat = engine.inputNode.outputFormat(forBus: 0)
                guard inputFormat.sampleRate > 0, inputFormat.channelCount > 0 else {
                    throw NSError(domain: "Ytype", code: 2,
                                  userInfo: [NSLocalizedDescriptionKey: "No microphone input available."])
                }
                try await speech.start(inputFormat: inputFormat)
                guard self.state == .recording, self.sessionID == id else {
                    await speech.cancel()
                    return
                }
                engine.inputNode.installTap(onBus: 0, bufferSize: 2048, format: inputFormat) { [weak self] buffer, _ in
                    guard let self else { return }
                    speech.feed(buffer)
                    let level = Self.rmsLevel(buffer)
                    Task { @MainActor in
                        guard self.state == .recording, self.sessionID == id else { return }
                        self.peakLevel = max(self.peakLevel, level)
                        self.pill.updateLevel(level)
                    }
                }
                engine.prepare()
                try engine.start()
                DebugLog.log("session \(id) recording: engine=\(self.currentEngineName) input=\(Int(inputFormat.sampleRate))Hz ch=\(inputFormat.channelCount)")
            } catch {
                self.abortSession(error: error)
            }
        }

        // Safety valve: never record forever.
        Task {
            try? await Task.sleep(for: .seconds(maxSessionSeconds))
            if self.sessionID == id { self.stopIfRecording() }
        }
    }

    func stop() {
        guard state == .recording else { return }
        state = .processing
        stopEngine()
        pill.show(mode: .processing)
        let id = sessionID

        let speech = activeEngine ?? appleEngine
        Task {
            let text = await speech.finish()
            guard self.sessionID == id else { return }
            self.pill.hide()
            self.state = .idle
            DebugLog.log("session \(id) finished: peakLevel=\(String(format: "%.3f", self.peakLevel)) chars=\(text.count) text=\"\(String(text.prefix(120)))\"")
            if !text.isEmpty {
                self.playSound("Purr")
                self.inserter.insert(self.appendSpace ? text + " " : text)
            }
        }
    }

    func cancel() {
        guard state == .recording else { return }
        sessionID += 1
        stopEngine()
        pill.hide()
        state = .idle
        let speech = activeEngine ?? appleEngine
        Task { await speech.cancel() }
    }

    private func abortSession(error: Error) {
        sessionID += 1
        stopEngine()
        pill.hide()
        state = .idle
        NSLog("Ytype dictation failed: \(error.localizedDescription)")
        playSound("Basso")
    }

    private func stopEngine() {
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
    }

    private func playSound(_ name: String) {
        guard soundEffects, let sound = NSSound(named: name) else { return }
        sound.volume = 0.3
        sound.play()
    }

    private nonisolated static func rmsLevel(_ buffer: AVAudioPCMBuffer) -> Float {
        guard let data = buffer.floatChannelData, buffer.frameLength > 0 else { return 0 }
        let n = Int(buffer.frameLength)
        var sum: Float = 0
        let samples = data[0]
        for i in 0..<n { sum += samples[i] * samples[i] }
        return sqrt(sum / Float(n))
    }
}
