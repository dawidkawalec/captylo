import FluidAudio
import Foundation

/// Whether a recording holds any speech, asked before it goes to an engine.
///
/// Whisper always writes something: on room noise it returns lines from its training data in any
/// language ("ご視聴ありがとうございました", "Спасибо.", "Merci."), and WhisperKit 1.1.0 has no working
/// no-speech check (its `noSpeechProb` is a constant 0). No list of phrases covers that, so the
/// voice detector of the meetings (Silero) decides.
///
/// Measured 2026-12-31 (peak probability): 461 of 464 real dictations reached at least 0.88, also
/// at an RMS of 0.0009; the quiet stretches between words stayed under 0.5 in 18 of 20.
struct SpeechPresence: Sendable {
    /// Below this nobody spoke: the recording is not transcribed at all.
    static let silence: Float = 0.5
    /// From here on it is speech; between the two the text is kept unless it is a known phantom.
    static let clearSpeech: Float = 0.85

    /// The detector when it is loaded. Nil never holds up a dictation: the take counts as speech.
    let detector: @Sendable () async -> (any SpeechDetecting)?

    /// The highest speech probability in the recording, read until `threshold` is reached. Nil
    /// without a detector or when it fails. The samples go in as recorded: brought to a common
    /// level, room noise scored as high as speech.
    func peakProbability(_ samples: [Float], stopAt threshold: Float = SpeechPresence.clearSpeech) async -> Float? {
        guard let detector = await detector() else { return nil }
        var state = await detector.initialState()
        var peak: Float = 0
        var start = 0
        do {
            while start < samples.count, peak < threshold {
                let end = min(start + VadManager.chunkSize, samples.count)
                let result = try await detector.process(Array(samples[start..<end]), state: state)
                state = result.state
                peak = max(peak, result.probability)
                start = end
            }
            return peak
        } catch {
            Log.transcription.error("Speech check failed: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }
}
