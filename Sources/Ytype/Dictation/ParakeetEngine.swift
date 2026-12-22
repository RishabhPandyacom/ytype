import AVFoundation
import FluidAudio

/// Parakeet-TDT 0.6B v2 (English) running on the Neural Engine via CoreML.
/// Audio is accumulated at 16kHz mono during the session and transcribed in
/// one pass on stop — the model is fast enough that this feels instant.
final class ParakeetEngine: ObservableObject {
    static let shared = ParakeetEngine()

    enum Status: Equatable {
        case idle
        case downloading
        case ready
        case failed(String)
    }

    @Published private(set) var status: Status = .idle
    /// 0...1 while the model downloads and compiles.
    @Published private(set) var progress: Double = 0
    @Published private(set) var phase = ""
    private var manager: AsrManager?

    private let lock = NSLock()
    private var samples: [Float] = []
    private var converter: AVAudioConverter?
    private let targetFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32,
                                             sampleRate: 16_000,
                                             channels: 1,
                                             interleaved: false)!

    @MainActor
    private func publish(status: Status? = nil, progress: Double? = nil, phase: String? = nil) {
        if let status { self.status = status }
        if let progress { self.progress = progress }
        if let phase { self.phase = phase }
    }

    var isReady: Bool { status == .ready && manager != nil }

    /// Downloads (first run, ~600MB) and loads the model, then warms it up
    /// with a second of silence so the first real dictation has no lag.
    func prepare() async {
        switch status {
        case .downloading, .ready: return
        case .idle, .failed: break
        }
        await publish(status: .downloading, progress: 0, phase: "Starting…")
        do {
            let models = try await AsrModels.downloadAndLoad(version: .v2) { [weak self] p in
                let text: String
                switch p.phase {
                case .listing: text = "Preparing…"
                case .downloading(let done, let total): text = "Downloading model (\(done)/\(total))"
                case .compiling: text = "Optimising for your Mac…"
                }
                Task { await self?.publish(progress: p.fractionCompleted, phase: text) }
            }
            let manager = AsrManager(config: .default, models: models)
            let layers = await manager.decoderLayerCount
            var warmupState = TdtDecoderState.make(decoderLayers: layers)
            _ = try? await manager.transcribe([Float](repeating: 0, count: 16_000),
                                              decoderState: &warmupState)
            self.manager = manager
            await publish(status: .ready, progress: 1, phase: "Ready")
        } catch {
            await publish(status: .failed(error.localizedDescription), phase: "Download failed")
            NSLog("Ytype: Parakeet model unavailable: \(error.localizedDescription)")
        }
    }
}

extension ParakeetEngine: SpeechEngine {
    func start(inputFormat: AVAudioFormat) async throws {
        guard isReady else {
            throw NSError(domain: "Ytype", code: 3,
                          userInfo: [NSLocalizedDescriptionKey: "Parakeet model not loaded."])
        }
        _ = takeSamples()
        converter = AVAudioConverter(from: inputFormat, to: targetFormat)
    }

    func feed(_ buffer: AVAudioPCMBuffer) {
        guard let converter, let out = converter.convertBuffer(buffer), let data = out.floatChannelData else { return }
        let chunk = Array(UnsafeBufferPointer(start: data[0], count: Int(out.frameLength)))
        lock.lock()
        samples.append(contentsOf: chunk)
        lock.unlock()
    }

    /// Atomically drains the accumulated session audio.
    private func takeSamples() -> [Float] {
        lock.withLock {
            let audio = samples
            samples = []
            return audio
        }
    }

    func finish() async -> String {
        converter = nil
        var audio = takeSamples()

        // Under ~0.4s of audio is never a real dictation.
        guard let manager, audio.count > 6_400 else { return "" }
        Self.normalizeGain(&audio)
        do {
            let layers = await manager.decoderLayerCount
            var state = TdtDecoderState.make(decoderLayers: layers)
            let result = try await manager.transcribe(audio, decoderState: &state)
            DebugLog.log("Parakeet transcribed \(String(format: "%.1f", result.duration))s of audio in \(Int(result.processingTime * 1000))ms")
            return result.text.trimmingCharacters(in: .whitespacesAndNewlines)
        } catch {
            NSLog("Ytype: Parakeet transcription failed: \(error.localizedDescription)")
            return ""
        }
    }

    /// A normal, non-shouted dictation often peaks around 0.01-0.05 depending
    /// on mic distance and macOS's input gain for the active device — quiet
    /// enough that the model frequently returns empty or truncated text.
    /// Boost quiet takes up to `targetPeak`; never touch already-loud audio,
    /// so this can only help and never clips or degrades a strong signal.
    private static let targetPeak: Float = 0.7
    private static func normalizeGain(_ audio: inout [Float]) {
        var peak: Float = 0
        for sample in audio { peak = max(peak, abs(sample)) }
        guard peak > 0.0001, peak < targetPeak else { return }
        let gain = targetPeak / peak
        for i in 0..<audio.count { audio[i] *= gain }
    }

    func cancel() async {
        converter = nil
        _ = takeSamples()
    }
}
