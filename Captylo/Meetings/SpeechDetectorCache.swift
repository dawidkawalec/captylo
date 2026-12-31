import Foundation

/// Loads the meeting VAD once and hands the same detector to both tracks and to every later
/// meeting (it keeps no stream state, `FluidSpeechDetector`). Callers that arrive while it loads
/// wait for that load. A failed load is not kept, so the transcriber's later retry loads again.
actor SpeechDetectorCache {
    private let load: @Sendable () async throws -> any SpeechDetecting
    private var loaded: (any SpeechDetecting)?
    private var loading: Task<any SpeechDetecting, any Error>?

    init(load: @escaping @Sendable () async throws -> any SpeechDetecting) {
        self.load = load
    }

    /// Loads the detector ahead of the first meeting (with the speech model and at launch),
    /// which downloads it once; the meetings then find it ready.
    func prewarm() async throws {
        _ = try await detector()
    }

    /// The detector for a dictation, which never waits: nil until it is loaded, and a missing one
    /// starts loading for the next take.
    func readyDetector() -> (any SpeechDetecting)? {
        if loaded == nil, loading == nil {
            Task { try? await prewarm() }
        }
        return loaded
    }

    func detector() async throws -> any SpeechDetecting {
        if let loaded { return loaded }
        if let loading {
            // Kept here too: this caller can resume before the one that started the load.
            let detector = try await loading.value
            loaded = detector
            return detector
        }
        let task = Task { [load] in try await load() }
        loading = task
        defer { loading = nil }
        let detector = try await task.value
        loaded = detector
        return detector
    }
}
