import Foundation
import Testing
@testable import Captylo

/// When the "Nowość" window may show, and what its button switches on.
@MainActor
struct WhatsNewTests {
    private static let suiteName = "com.captylo.app.tests.whats-new"

    private func makeSettings(onboardingDone: Bool = true) throws -> AppSettings {
        let defaults = try #require(UserDefaults(suiteName: Self.suiteName))
        defaults.removePersistentDomain(forName: Self.suiteName)
        let settings = AppSettings(defaults: defaults)
        settings.onboardingDone = onboardingDone
        return settings
    }

    @Test func showsOnceAfterAnUpdate() throws {
        let settings = try makeSettings()
        #expect(WhatsNew.shouldShow(settings))
        WhatsNew.markSeen(settings)
        #expect(!WhatsNew.shouldShow(settings))
    }

    @Test func aNewUserNeverSeesIt() throws {
        let settings = try makeSettings(onboardingDone: false)
        #expect(!WhatsNew.shouldShow(settings))
        // The launch marks it as seen, so finishing the onboarding does not bring it up later.
        WhatsNew.markSeen(settings)
        settings.onboardingDone = true
        #expect(!WhatsNew.shouldShow(settings))
    }

    @Test func staysAwayWhenTheShortcutIsAlreadyOn() throws {
        let settings = try makeSettings()
        settings.setTextShortcut(id: BuiltInTextShortcuts.cleanupID, isEnabled: true)
        #expect(!WhatsNew.shouldShow(settings))
    }

    @Test func staysAwayWhenAnotherShortcutHasTheKeys() throws {
        let settings = try makeSettings()
        settings.saveTextShortcut(TextShortcut(name: "Mój", prompt: "Rewrite.", trigger: .doubleCopy, isEnabled: true))
        #expect(!WhatsNew.shouldShow(settings))
    }

    @Test func staysAwayWhenTheKeysWereChanged() throws {
        let settings = try makeSettings()
        var cleanup = BuiltInTextShortcuts.cleanup
        cleanup.trigger = nil
        settings.saveTextShortcut(cleanup)
        #expect(!WhatsNew.shouldShow(settings))
    }

    @Test func enableTurnsOnlyTheCleanupOn() throws {
        let settings = try makeSettings()
        WhatsNew.enable(settings)
        #expect(settings.textShortcuts.filter(\.isEnabled).map(\.id) == [BuiltInTextShortcuts.cleanupID])
    }
}
