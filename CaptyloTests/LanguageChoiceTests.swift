import Foundation
import Testing
@testable import Captylo

/// Scores are logarithms of the probabilities the model really gave (synthetic voice, 2026-12-31).
struct LanguageChoiceTests {
    private func pick(_ probabilities: [String: Float], languages: [String], strict: Bool = false) -> String? {
        LanguageChoice(languages: languages, strict: strict).pick(from: probabilities.mapValues { log($0) })
    }

    /// "Tak, tak, tak." came back as "Так, так, так.".
    private static let tak: [String: Float] = ["ru": 0.89, "pl": 0.05, "uk": 0.02, "en": 0.01, "de": 0.03]

    @Test func aShortTakeStaysInTheUsersLanguages() {
        #expect(pick(Self.tak, languages: ["pl", "en"]) == "pl")
        #expect(pick(["pt": 0.72, "es": 0.2, "en": 0.03, "pl": 0.05], languages: ["pl", "en"]) == "pl")
    }

    @Test func theUsersLanguagesCompeteWithEachOther() {
        #expect(pick(["en": 0.95, "pl": 0.01, "es": 0.04], languages: ["pl", "en"]) == "en")
        #expect(pick(["en": 0.01, "pl": 0.99], languages: ["pl", "en"]) == "pl")
    }

    /// The default list is a guess, so clear speech in another language still comes through.
    @Test func aClearForeignSentenceWinsOverTheDefaultList() {
        let german: [String: Float] = ["de": 0.99, "en": 0.005, "pl": 0.005]
        #expect(pick(german, languages: ["pl", "en"]) == "de")
        #expect(pick(german, languages: ["pl", "en"], strict: true) != "de")
    }

    @Test func noLanguagesMeansAnyLanguage() {
        #expect(pick(Self.tak, languages: []) == "ru")
        #expect(pick(Self.tak, languages: ["xx"], strict: true) == "ru", "unknown codes never block a take")
        #expect(pick([:], languages: ["pl"]) == nil)
    }

    @Test func defaultLanguagesComeFromTheMac() {
        #expect(TranscriptionLanguages.defaultSpoken(preferred: ["pl-PL", "en-PL"], region: "PL") == ["pl", "en"])
        #expect(TranscriptionLanguages.defaultSpoken(preferred: ["en-US"], region: "PL") == ["en", "pl"])
        #expect(TranscriptionLanguages.defaultSpoken(preferred: ["de-DE"], region: "DE") == ["de", "en"])
        #expect(TranscriptionLanguages.defaultSpoken(preferred: [], region: nil) == ["en"])
    }

    @MainActor
    @Test func theChoiceIsStrictOnlyWhenTheUserMadeIt() throws {
        let suite = "captylo.tests.language-choice"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = AppSettings(defaults: defaults)
        #expect(!settings.languageChoice.strict)
        #expect(settings.languageChoice.languages.contains("en"))

        settings.spokenLanguages = ["pl", "en"]
        #expect(AppSettings(defaults: defaults).languageChoice == LanguageChoice(languages: ["pl", "en"], strict: true))
    }
}
