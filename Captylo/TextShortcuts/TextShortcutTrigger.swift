import AppKit

/// The keys that run a `TextShortcut`.
enum TextShortcutTrigger: Codable, Hashable, Sendable {
    /// ⌘C pressed twice in a row (`HotkeyTap.doubleCopyWindow`). Both presses reach the app, so
    /// the original text stays on the clipboard. Works only in a field that can be edited:
    /// elsewhere copying twice is just a habit and must do nothing.
    case doubleCopy
    /// A combo registered system-wide (`GlobalShortcut`); it never reaches the focused app.
    case combo(Hotkey)

    /// "⌘C ⌘C", "⌃⌥⌘E".
    var displayName: String {
        switch self {
        case .doubleCopy: return "⌘C ⌘C"
        case .combo(let hotkey): return hotkey.displayName
        }
    }

    /// Why these keys cannot run a shortcut (Polish text), or nil when they can. Another text
    /// shortcut with the same keys is no reason: only one of them is on at a time
    /// (`AppSettings.saveTextShortcut`), so ⌘C ⌘C can go to the user's own prompt.
    @MainActor
    static func validate(_ trigger: TextShortcutTrigger, dictation: Hotkey) -> String? {
        guard case .combo(let hotkey) = trigger else { return nil }
        if hotkey.kind == .modifierOnly {
            return String(localized: "Dodaj do modyfikatorów zwykły klawisz, np. ⌃⌥⌘E.")
        }
        if let error = Hotkey.validate(hotkey) {
            return error
        }
        let flags = hotkey.modifierFlags
        if flags.contains(.function) {
            return String(localized: "Fn nie działa w tych skrótach. Użyj ⌃, ⌥, ⇧ lub ⌘.")
        }
        if !KeyCode.isFunctionKey(hotkey.keyCode), flags.isDisjoint(with: [.command, .control]) {
            return String(localized: "Dodaj ⌘ lub ⌃. Sam ⌥ z literą wpisuje polskie znaki.")
        }
        if hotkey == dictation {
            return String(localized: "Tym skrótem włączasz dyktowanie.")
        }
        if GlobalShortcut.fixed.contains(GlobalShortcut.Combo(hotkey)) {
            return String(localized: "Captylo już używa tego skrótu do czegoś innego.")
        }
        return nil
    }
}
