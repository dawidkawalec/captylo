import Foundation

/// The one-time "Nowość" window after an update. `current` names the feature it presents: give it
/// a new value (and new copy in `WhatsNewView`) to announce something else.
@MainActor
enum WhatsNew {
    static let current = "text-shortcuts"

    /// True once per announcement, for people who already used Captylo before the update.
    static func shouldShow(_ settings: AppSettings) -> Bool {
        guard settings.onboardingDone, settings.whatsNewSeen != current else { return false }
        return isWorthOffering(settings)
    }

    /// False when ⌘C ⌘C is in use already, or "Oczyść tekst" was moved to other keys: switching it
    /// on from the window would take the keys from another shortcut or not do what the text says.
    private static func isWorthOffering(_ settings: AppSettings) -> Bool {
        let shortcuts = settings.textShortcuts
        guard !shortcuts.contains(where: { $0.isEnabled && $0.trigger == .doubleCopy }) else { return false }
        return settings.textShortcut(id: BuiltInTextShortcuts.cleanupID).map {
            !$0.isEnabled && $0.trigger == .doubleCopy
        } ?? false
    }

    static func markSeen(_ settings: AppSettings) {
        settings.whatsNewSeen = current
    }

    /// "Włącz": the built-in "Oczyść tekst" on ⌘C ⌘C.
    static func enable(_ settings: AppSettings) {
        settings.setTextShortcut(id: BuiltInTextShortcuts.cleanupID, isEnabled: true)
    }
}
