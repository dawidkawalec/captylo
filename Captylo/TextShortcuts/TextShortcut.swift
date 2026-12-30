import Foundation

/// One "Skrót do zaznaczonego tekstu": the user selects text in any app, presses the trigger and
/// the AI's version takes its place. Each has its own name, keys and prompt, and is off until
/// the user turns it on. Stored as JSON in `AppSettings.textShortcuts`.
struct TextShortcut: Codable, Identifiable, Hashable, Sendable {
    var id: UUID
    var name: String
    /// SF Symbol shown next to the name.
    var symbol: String
    /// System prompt; may contain `{DICTIONARY}` (see `CleanupPrompt.system`).
    var prompt: String
    /// Nil only in a draft (a new shortcut, a duplicate) until the user picks the keys.
    var trigger: TextShortcutTrigger?
    var isEnabled: Bool
    /// Set for the shortcut Captylo ships with (`BuiltInTextShortcuts`), nil for the user's own.
    var builtInKey: String?

    /// One deadline for every shortcut: nothing is pasted meanwhile and the original stays, so a
    /// slow answer costs nothing but the wait.
    static let deadline: Duration = .seconds(15)

    init(
        id: UUID = UUID(),
        name: String,
        symbol: String = AIMode.defaultSymbol,
        prompt: String,
        trigger: TextShortcutTrigger?,
        isEnabled: Bool = false,
        builtInKey: String? = nil
    ) {
        self.id = id
        self.name = name
        self.symbol = symbol
        self.prompt = prompt
        self.trigger = trigger
        self.isEnabled = isEnabled
        self.builtInKey = builtInKey
    }

    var isBuiltIn: Bool { builtInKey != nil }

    /// "Oczyść tekst" with its shipped prompt only fixes mistakes, so an answer that reads like
    /// another text is thrown away (`TextShortcutResult`). An edited prompt may ask for anything.
    var onlyFixesMistakes: Bool {
        builtInKey == BuiltInTextShortcuts.cleanupKey && prompt == BuiltInTextShortcuts.cleanupPrompt
    }

    /// What one call sends: the prompt with the dictionary filled in. Never the misheard pairs or
    /// the style profile (they describe dictation) and never the app's name. The kind is
    /// `rewrite`, so a one-word selection is sent too.
    func job(vocabulary: [String]) -> EnhancementJob {
        EnhancementJob(
            systemPrompt: CleanupPrompt.system(template: prompt, vocabulary: vocabulary),
            kind: .rewrite,
            deadline: Self.deadline
        )
    }

    /// Starting point for "Dodaj skrót": no keys yet, on as soon as it is saved (setting it up is
    /// the user's explicit choice).
    static func newCustom() -> TextShortcut {
        TextShortcut(
            name: String(localized: "Nowy skrót"),
            prompt: BuiltInTextShortcuts.customTemplate,
            trigger: nil,
            isEnabled: true
        )
    }

    /// A user-owned copy without keys (they stay with the original); stored only on Zapisz.
    func duplicated() -> TextShortcut {
        TextShortcut(
            name: String(localized: "\(name) (kopia)"),
            symbol: symbol,
            prompt: prompt,
            trigger: nil,
            isEnabled: true
        )
    }

    // MARK: Codable

    private enum CodingKeys: String, CodingKey {
        case id, name, symbol, prompt, trigger, isEnabled, builtInKey
    }

    /// Tolerant decoding: a missing or unknown field falls back to a default instead of dropping
    /// the whole list. Without readable keys the shortcut is off.
    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        builtInKey = try container.decodeIfPresent(String.self, forKey: .builtInKey)
        let shipped = builtInKey.flatMap(BuiltInTextShortcuts.shortcut(forKey:))
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? shipped?.id ?? UUID()
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? shipped?.name ?? ""
        symbol = try container.decodeIfPresent(String.self, forKey: .symbol) ?? shipped?.symbol ?? AIMode.defaultSymbol
        prompt = try container.decodeIfPresent(String.self, forKey: .prompt) ?? shipped?.prompt ?? ""
        trigger = try? container.decodeIfPresent(TextShortcutTrigger.self, forKey: .trigger)
        isEnabled = try container.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? false
        if trigger == nil {
            isEnabled = false
        }
    }

    /// A built-in stores only what the user changed: switching it on must not freeze today's
    /// prompt, or its name in today's language.
    func encode(to encoder: any Encoder) throws {
        let shipped = builtInKey.flatMap(BuiltInTextShortcuts.shortcut(forKey:))
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        if name != shipped?.name { try container.encode(name, forKey: .name) }
        if symbol != shipped?.symbol { try container.encode(symbol, forKey: .symbol) }
        if prompt != shipped?.prompt { try container.encode(prompt, forKey: .prompt) }
        try container.encodeIfPresent(trigger, forKey: .trigger)
        try container.encode(isEnabled, forKey: .isEnabled)
        try container.encodeIfPresent(builtInKey, forKey: .builtInKey)
    }
}
