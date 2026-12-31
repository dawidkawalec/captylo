import Foundation

/// Language picker values. `auto` is stored in settings and maps to `nil` on the engine side.
enum TranscriptionLanguages {
    static let auto = "auto"

    /// The 25 European languages offered in the picker (the set of the earlier Parakeet engine;
    /// Whisper knows all of them and many more). ISO 639-1 codes, as WhisperKit expects them.
    static let codes: [String] = [
        "bg", "cs", "da", "de", "el", "en", "es", "et", "fi", "fr", "hr", "hu", "it",
        "lt", "lv", "mt", "nl", "pl", "pt", "ro", "ru", "sk", "sl", "sv", "uk",
    ]

    /// The languages "Automatycznie" expects until the user picks their own: the ones of the Mac,
    /// the one of its region (a Mac in English in Poland speaks Polish too) and English.
    static func defaultSpoken(
        preferred: [String] = Locale.preferredLanguages,
        region: String? = Locale.current.region?.identifier
    ) -> [String] {
        let regional = region.map { Locale.Language(identifier: "und-\($0)").maximalIdentifier }
        let codes = (preferred + [regional, "en"].compactMap { $0 })
            .compactMap { Locale.Language(identifier: $0).languageCode?.identifier }
            .filter { $0 != "und" }
        return codes.reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
    }

    /// Settings value -> engine value (`auto` becomes nil).
    static func engineCode(for setting: String) -> String? {
        setting == auto ? nil : setting
    }
}
