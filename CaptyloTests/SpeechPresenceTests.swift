import FluidAudio
import Foundation
import Testing
@testable import Captylo

/// A detector that answers with the given probabilities, chunk by chunk.
private actor ProbabilityDetector: SpeechDetecting {
    private(set) var chunks = 0
    private let probabilities: [Float]
    private let fails: Bool

    init(_ probabilities: [Float], fails: Bool = false) {
        self.probabilities = probabilities
        self.fails = fails
    }

    func initialState() async -> VadStreamState { .initial() }

    func process(_ chunk: [Float], state: VadStreamState) async throws -> VadStreamResult {
        defer { chunks += 1 }
        if fails { throw ScriptedFailure() }
        return VadStreamResult(state: state, event: nil, probability: probabilities[min(chunks, probabilities.count - 1)])
    }
}

struct SpeechPresenceTests {
    /// Four detector chunks.
    private static let samples = [Float](repeating: 0.01, count: 4 * VadManager.chunkSize)

    private func router(_ local: TranscriptionFakeLocalTranscriber, detector: (any SpeechDetecting)?) -> TranscriptionRouter {
        TranscriptionRouter(
            local: local,
            localInstalled: { true },
            elevenLabs: ElevenLabsSTT(session: TranscriptionStubURLProtocol.makeSession(), credentialProvider: { TranscriptionFixtures.ownKey(nil) }),
            presence: SpeechPresence(detector: { detector })
        )
    }

    private func text(_ said: String, probabilities: [Float], fails: Bool = false) async throws -> (text: String, calls: Int) {
        let local = TranscriptionFakeLocalTranscriber(text: said)
        let router = router(local, detector: ProbabilityDetector(probabilities, fails: fails))
        let audio = try TranscriptionFixtures.capturedAudio(samples: Self.samples)
        let result = try await router.transcribe(audio, engine: .local, language: nil, vocabulary: [])
        return (result.text, local.transcribeCalls)
    }

    /// The bug: the user says nothing and gets a line from a film in some language.
    @Test(arguments: ["ご視聴ありがとうございました", "Спасибо.", "Welcome inside the historic principal."])
    func aRecordingWithoutSpeechNeverReachesTheEngine(phantom: String) async throws {
        let result = try await text(phantom, probabilities: [0.1, 0.35, 0.2])
        #expect(result.text == "")
        #expect(result.calls == 0)
    }

    @Test func oneSpokenWordInALongSilenceIsTranscribed() async throws {
        let result = try await text("Tak.", probabilities: [0.05, 0.05, 0.05, 0.93])
        #expect(result.text == "Tak.")
    }

    @Test func aDoubtfulRecordingLosesOnlyKnownPhantoms() async throws {
        #expect(try await text("ご視聴ありがとうございました", probabilities: [0.6]).text == "")
        #expect(try await text("Субтитры сделал DimaTorzok", probabilities: [0.6]).text == "")
        #expect(try await text("Dziękujemy za obejrzenie.", probabilities: [0.6]).text == "")
        #expect(try await text("Merci.", probabilities: [0.6]).text == "")
        #expect(try await text("Idę do sklepu.", probabilities: [0.6]).text == "Idę do sklepu.")
    }

    /// A quiet microphone: the amplitude alone must not turn a spoken "Dziękuję." into silence.
    @Test func clearSpeechKeepsEveryPhrase() async throws {
        let local = TranscriptionFakeLocalTranscriber(text: "Dziękuję.")
        let router = router(local, detector: ProbabilityDetector([0.99]))
        let quiet = try TranscriptionFixtures.capturedAudio(samples: Self.samples.map { $0 * 0.1 })
        #expect(try await router.transcribe(quiet, engine: .local, language: "pl", vocabulary: []).text == "Dziękuję.")
    }

    @Test func withoutADetectorTheTakeIsTranscribed() async throws {
        #expect(try await text("Cześć.", probabilities: [0], fails: true).text == "Cześć.")
        let local = TranscriptionFakeLocalTranscriber(text: "Cześć.")
        let audio = try TranscriptionFixtures.capturedAudio(samples: Self.samples)
        #expect(try await router(local, detector: nil).transcribe(audio, engine: .local, language: nil, vocabulary: []).text == "Cześć.")
    }

    @Test func theCheckStopsAtTheFirstClearSpeech() async {
        let detector = ProbabilityDetector([0.99])
        let peak = await SpeechPresence(detector: { detector }).peakProbability(Self.samples)
        #expect(peak == 0.99)
        #expect(await detector.chunks == 1)
    }

    @Test func livePreviewStaysEmptyOnSilence() async throws {
        let engine = TranscriptionFakeLocalTranscriber(text: "Merci.")
        let detector = ProbabilityDetector([0.1])
        let buffer = SampleBuffer()
        buffer.append(Self.samples)
        let preview = LivePreview(engine: engine, tick: .milliseconds(10), presence: SpeechPresence(detector: { detector }))
        let consumer = Task { for await _ in preview.updates(buffer: buffer, language: nil) {} }
        try await Task.sleep(for: .milliseconds(150))
        consumer.cancel()
        #expect(await detector.chunks > 0)
        #expect(engine.previewCalls == 0)
    }

    @Test func theCacheHandsOutTheDetectorOnlyOnceLoaded() async throws {
        let detector = ProbabilityDetector([0.1])
        let cache = SpeechDetectorCache { detector }
        #expect(await cache.readyDetector() == nil, "a dictation never waits for the load")
        try await cache.prewarm()
        #expect(await cache.readyDetector() != nil)
    }
}
