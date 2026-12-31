import CoreML
import Foundation
@preconcurrency import WhisperKit

/// Picks the language of a take in "Automatycznie". Whisper scores about 100 languages, and on a
/// short or weak take the winner is often a stranger ("Tak, tak, tak." came back as "Так, так,
/// так.", another take in Portuguese), so the languages the user speaks go first.
struct LanguageChoice: Sendable, Equatable {
    /// How sure the model must be of a language outside a list the user did not make. Whole
    /// sentences score 0.95-1.00, the wrong picks scored 0.89 at most (measured 2026-12-31).
    static let clearlyForeign: Float = 0.95

    /// ISO 639-1 codes. Empty: every language is equal.
    var languages: [String] = []
    /// The user picked the languages: nothing else is ever chosen.
    var strict = false

    /// The language for these raw scores (logits), nil only without scores. No chance involved:
    /// the same audio always gets the same language.
    func pick(from scores: [String: Float]) -> String? {
        guard let top = Self.best(scores) else { return nil }
        guard let own = Self.best(scores.filter { languages.contains($0.key) }), own.key != top.key else { return top.key }
        if strict { return own.key }
        let sum = scores.values.reduce(Float(0)) { $0 + exp($1 - top.value) }
        return 1 / sum >= Self.clearlyForeign ? top.key : own.key
    }

    private static func best(_ scores: [String: Float]) -> (key: String, value: Float)? {
        scores.max { ($0.value, $1.key) < ($1.value, $0.key) }
    }
}

/// WhisperKit's text decoder with its language detection replaced by `LanguageChoice`; everything
/// else goes to the original. WhisperKit detects again at every temperature of its fallback and
/// samples there at random, so a hard take could change language between two tries.
final class LanguageChoosingDecoder: TextDecoding, WhisperMLModel {
    private let base = TextDecoder()
    /// Set by `WhisperEngine` before each pass (passes run one at a time).
    var choice = LanguageChoice()

    var model: MLModel? {
        get { base.model }
        set { base.model = newValue }
    }
    var tokenizer: WhisperTokenizer? {
        get { base.tokenizer }
        set { base.tokenizer = newValue }
    }
    var isModelMultilingual: Bool {
        get { base.isModelMultilingual }
        set { base.isModelMultilingual = newValue }
    }
    var logitsFilters: [any LogitsFiltering]? {
        get { base.logitsFilters }
        set { base.logitsFilters = newValue }
    }
    var supportsWordTimestamps: Bool { base.supportsWordTimestamps }
    var logitsSize: Int? { base.logitsSize }
    var kvCacheEmbedDim: Int? { base.kvCacheEmbedDim }
    var kvCacheMaxSequenceLength: Int? { base.kvCacheMaxSequenceLength }
    var windowSize: Int? { base.windowSize }
    var embedSize: Int? { base.embedSize }

    func unloadModel() {
        base.unloadModel()
    }

    func predictLogits(_ inputs: any TextDecoderInputType) async throws -> TextDecoderOutputType? {
        try await base.predictLogits(inputs)
    }

    func decodeText(
        from encoderOutput: any AudioEncoderOutputType,
        using decoderInputs: any DecodingInputsType,
        sampler tokenSampler: TokenSampling,
        options decoderOptions: DecodingOptions,
        callback: TranscriptionCallback?
    ) async throws -> DecodingResult {
        try await base.decodeText(from: encoderOutput, using: decoderInputs, sampler: tokenSampler, options: decoderOptions, callback: callback)
    }

    func detectLanguage(
        from encoderOutput: any AudioEncoderOutputType,
        using decoderInputs: any DecodingInputsType,
        sampler tokenSampler: TokenSampling,
        options: DecodingOptions,
        temperature: FloatType
    ) async throws -> DecodingResult {
        guard let tokenizer else { throw WhisperError.tokenizerUnavailable() }
        let codes = tokenizer.allLanguageTokens.map { ($0, tokenizer.decode(tokens: [$0]).trimmingSpecialTokenCharacters()) }
        let sampler = LanguageSampler(choice: choice, tokens: Dictionary(codes.map { ($0.1, $0.0) }, uniquingKeysWith: min))
        return try await base.detectLanguage(from: encoderOutput, using: decoderInputs, sampler: sampler, options: options, temperature: 0)
    }
}

/// The "sampler" WhisperKit asks for the language token.
private struct LanguageSampler: TokenSampling {
    let choice: LanguageChoice
    /// Language code -> its token.
    let tokens: [String: Int]

    func update(tokens sampled: [Int], logits: MLMultiArray, logProbs: [Float]) async -> SamplingResult {
        let scores = tokens.filter { $0.value < logits.count }.mapValues { logits[$0].floatValue }
        // The last sampled token is the start token: WhisperKit then falls back to its default.
        let token = choice.pick(from: scores).flatMap { tokens[$0] } ?? sampled.last ?? 0
        return SamplingResult(tokens: sampled + [token], logProbs: logProbs + [0], completed: false)
    }

    func finalize(tokens: [Int], logProbs: [Float]) -> SamplingResult {
        SamplingResult(tokens: tokens, logProbs: logProbs, completed: true)
    }
}
