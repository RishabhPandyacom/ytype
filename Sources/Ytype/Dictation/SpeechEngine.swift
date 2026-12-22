import AVFoundation

/// A dictation session backend: receives mic buffers, returns the transcript.
protocol SpeechEngine: AnyObject {
    func start(inputFormat: AVAudioFormat) async throws
    func feed(_ buffer: AVAudioPCMBuffer)
    func finish() async -> String
    func cancel() async
}

extension Transcriber: SpeechEngine {}
