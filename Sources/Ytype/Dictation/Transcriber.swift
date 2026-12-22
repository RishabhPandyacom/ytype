import AVFoundation
import Speech

/// Streams microphone audio into Apple's on-device SpeechAnalyzer (macOS 26+)
/// and accumulates the transcribed English text.
final class Transcriber {
    private var analyzer: SpeechAnalyzer?
    private var module: SpeechTranscriber?
    private var inputBuilder: AsyncStream<AnalyzerInput>.Continuation?
    private var converter: AVAudioConverter?
    private var resultsTask: Task<Void, Never>?

    private var finalizedText = ""
    private var volatileText = ""

    static let locale = Locale(identifier: "en-US")

    /// Download the on-device English model if it isn't installed yet.
    static func ensureModelInstalled() async throws {
        let module = SpeechTranscriber(locale: locale,
                                       transcriptionOptions: [],
                                       reportingOptions: [],
                                       attributeOptions: [])
        if let request = try await AssetInventory.assetInstallationRequest(supporting: [module]) {
            try await request.downloadAndInstall()
        }
    }

    func start(inputFormat: AVAudioFormat) async throws {
        finalizedText = ""
        volatileText = ""

        let module = SpeechTranscriber(locale: Self.locale,
                                       transcriptionOptions: [],
                                       reportingOptions: [.volatileResults],
                                       attributeOptions: [])
        self.module = module
        if let request = try await AssetInventory.assetInstallationRequest(supporting: [module]) {
            try await request.downloadAndInstall()
        }

        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [module]) else {
            throw NSError(domain: "Ytype", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "No compatible audio format for the speech model."])
        }
        converter = AVAudioConverter(from: inputFormat, to: format)

        resultsTask = Task { [weak self] in
            do {
                for try await result in module.results {
                    guard let self else { return }
                    let text = String(result.text.characters)
                    if result.isFinal {
                        self.appendFinal(text)
                        self.volatileText = ""
                    } else {
                        self.volatileText = text
                    }
                }
            } catch {
                // Session ended (or was cancelled); accumulated text is kept.
            }
        }

        let (stream, continuation) = AsyncStream<AnalyzerInput>.makeStream()
        inputBuilder = continuation
        let analyzer = SpeechAnalyzer(modules: [module])
        self.analyzer = analyzer
        try await analyzer.start(inputSequence: stream)
    }

    /// Called from the audio render thread with raw mic buffers.
    func feed(_ buffer: AVAudioPCMBuffer) {
        guard let converter, let inputBuilder, let out = converter.convertBuffer(buffer) else { return }
        inputBuilder.yield(AnalyzerInput(buffer: out))
    }

    /// Ends the session and waits for the final transcription.
    func finish() async -> String {
        inputBuilder?.finish()
        try? await analyzer?.finalizeAndFinishThroughEndOfInput()
        await resultsTask?.value
        tearDown()
        let text = (finalizedText + volatileText)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        finalizedText = ""
        volatileText = ""
        return text
    }

    /// Aborts the session, discarding everything.
    func cancel() async {
        inputBuilder?.finish()
        await analyzer?.cancelAndFinishNow()
        resultsTask?.cancel()
        tearDown()
        finalizedText = ""
        volatileText = ""
    }

    private func appendFinal(_ text: String) {
        if !finalizedText.isEmpty,
           let last = finalizedText.last, !last.isWhitespace,
           let first = text.first, !first.isWhitespace {
            finalizedText += " "
        }
        finalizedText += text
    }

    private func tearDown() {
        analyzer = nil
        module = nil
        inputBuilder = nil
        converter = nil
        resultsTask = nil
    }
}
