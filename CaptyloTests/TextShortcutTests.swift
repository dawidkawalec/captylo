import AppKit
import Foundation
import Testing
@testable import Captylo

/// The text shortcut model: keys, stored form, settings and the check of the AI's answer.
@MainActor
struct TextShortcutTests {
    private static let suiteName = "com.captylo.app.tests.text-shortcuts"
    private static let comboE = Hotkey(kind: .key, keyCode: 0x0E, flags: [.control, .option, .command])

    private func makeSettings() throws -> AppSettings {
        let defaults = try #require(UserDefaults(suiteName: Self.suiteName))
        defaults.removePersistentDomain(forName: Self.suiteName)
        return AppSettings(defaults: defaults)
    }

    private func own(_ trigger: TextShortcutTrigger?, name: String = "Mój") -> TextShortcut {
        TextShortcut(name: name, prompt: "Rewrite.", trigger: trigger, isEnabled: true)
    }

    // MARK: Settings

    @Test func onlyTheBuiltInIsThereAndItIsOff() throws {
        let settings = try makeSettings()
        let shortcut = try #require(settings.textShortcuts.first)
        #expect(settings.textShortcuts.count == 1)
        #expect(shortcut.builtInKey == BuiltInTextShortcuts.cleanupKey)
        #expect(shortcut.trigger == .doubleCopy)
        #expect(!shortcut.isEnabled)
    }

    @Test func savingAddsThenUpdates() throws {
        let settings = try makeSettings()
        var shortcut = own(.combo(Self.comboE))
        settings.saveTextShortcut(shortcut)
        #expect(settings.textShortcuts.map(\.name) == ["Oczyść tekst", "Mój"])
        shortcut.name = "Inny"
        settings.saveTextShortcut(shortcut)
        #expect(settings.textShortcuts.map(\.name) == ["Oczyść tekst", "Inny"])
        #expect(settings.textShortcut(id: shortcut.id)?.isEnabled == true)
    }

    @Test func theSameKeysBelongToOneShortcutAtATime() throws {
        let settings = try makeSettings()
        settings.setTextShortcut(id: BuiltInTextShortcuts.cleanupID, isEnabled: true)
        let mine = own(.doubleCopy)
        settings.saveTextShortcut(mine)
        #expect(settings.textShortcuts.map(\.isEnabled) == [false, true])
        settings.setTextShortcut(id: BuiltInTextShortcuts.cleanupID, isEnabled: true)
        #expect(settings.textShortcuts.map(\.isEnabled) == [true, false])
        // Switching one off leaves the other as it is.
        settings.setTextShortcut(id: BuiltInTextShortcuts.cleanupID, isEnabled: false)
        #expect(settings.textShortcuts.map(\.isEnabled) == [false, false])
    }

    @Test func withoutKeysItStaysOff() throws {
        let settings = try makeSettings()
        let mine = own(nil)
        settings.saveTextShortcut(mine)
        #expect(settings.textShortcut(id: mine.id)?.isEnabled == false)
        settings.setTextShortcut(id: mine.id, isEnabled: true)
        #expect(settings.textShortcut(id: mine.id)?.isEnabled == false)
    }

    @Test func onlyOwnShortcutsCanBeDeleted() throws {
        let settings = try makeSettings()
        let mine = own(.combo(Self.comboE))
        settings.saveTextShortcut(mine)
        settings.deleteTextShortcut(id: BuiltInTextShortcuts.cleanupID)
        settings.deleteTextShortcut(id: mine.id)
        #expect(settings.textShortcuts.map(\.id) == [BuiltInTextShortcuts.cleanupID])
    }

    // MARK: Stored form

    @Test func aBuiltInStoresOnlyWhatChanged() throws {
        var shortcut = BuiltInTextShortcuts.cleanup
        shortcut.isEnabled = true
        let json = try #require(String(data: JSONEncoder().encode(shortcut), encoding: .utf8))
        #expect(!json.contains("proofread"), "today's prompt is not frozen in the settings")
        #expect(!json.contains("Oczyść"))
        #expect(try JSONDecoder().decode(TextShortcut.self, from: Data(json.utf8)) == shortcut)

        shortcut.prompt = "Mój prompt"
        let edited = try JSONDecoder().decode(TextShortcut.self, from: JSONEncoder().encode(shortcut))
        #expect(edited.prompt == "Mój prompt")
        #expect(!edited.onlyFixesMistakes)
    }

    @Test func ownShortcutsSurviveARoundTrip() throws {
        for trigger in [TextShortcutTrigger.doubleCopy, .combo(Self.comboE)] {
            let shortcut = own(trigger)
            #expect(try JSONDecoder().decode(TextShortcut.self, from: JSONEncoder().encode(shortcut)) == shortcut)
        }
    }

    @Test func unreadableKeysSwitchItOffInsteadOfDroppingTheList() throws {
        let json = #"[{"name":"A","prompt":"p","isEnabled":true,"trigger":{"future":{}}},{"name":"B"}]"#
        let shortcuts = try JSONDecoder().decode([TextShortcut].self, from: Data(json.utf8))
        #expect(shortcuts.map(\.name) == ["A", "B"])
        #expect(shortcuts.allSatisfy { !$0.isEnabled && $0.trigger == nil })
    }

    @Test func aDuplicateIsTheUsersAndHasNoKeys() {
        let copy = BuiltInTextShortcuts.cleanup.duplicated()
        #expect(copy.id != BuiltInTextShortcuts.cleanupID)
        #expect(!copy.isBuiltIn)
        #expect(copy.trigger == nil)
        #expect(copy.prompt == BuiltInTextShortcuts.cleanupPrompt)
    }

    // MARK: Keys

    @Test func validKeysPass() {
        #expect(TextShortcutTrigger.validate(.doubleCopy, dictation: .rightOption) == nil)
        #expect(TextShortcutTrigger.validate(.combo(Self.comboE), dictation: .rightOption) == nil)
        let f13 = Hotkey(kind: .key, keyCode: KeyCode.f13, flags: [])
        #expect(TextShortcutTrigger.validate(.combo(f13), dictation: .rightOption) == nil)
    }

    @Test func keysThatCannotWorkAreRefused() {
        let refused: [Hotkey] = [
            .rightCommand, // modifiers only
            Hotkey(kind: .key, keyCode: KeyCode.v, flags: [.command]), // system
            Hotkey(kind: .key, keyCode: 0x0E, flags: [.option]), // types "ę"
            Hotkey(kind: .key, keyCode: 0x0E, flags: [.option, .shift]), // types "Ę"
            Hotkey(kind: .key, keyCode: 0x0E, flags: [.function, .command]), // Carbon has no Fn
            Hotkey(kind: .key, keyCode: KeyCode.p, flags: [.control, .option, .command]), // "Popraw"
        ]
        for hotkey in refused {
            #expect(TextShortcutTrigger.validate(.combo(hotkey), dictation: .rightOption) != nil, "\(hotkey.displayName)")
        }
        #expect(TextShortcutTrigger.validate(.combo(Self.comboE), dictation: Self.comboE) != nil)
    }

    @Test func aRecordedComboSurvivesCarbon() {
        let combo = GlobalShortcut.Combo(Self.comboE)
        #expect(combo.keyCode == 0x0E)
        #expect(combo.modifierFlags == [.control, .option, .command])
        #expect(combo.display == "⌃⌥⌘E")
        #expect(GlobalShortcut.Combo(Hotkey(kind: .key, keyCode: KeyCode.m, flags: [.control, .option, .command])) == GlobalShortcut.meeting)
    }

    @Test func onlyEnabledShortcutsTakeTheirKeys() {
        var watched: [Bool] = []
        var runs: [UUID] = []
        let triggers = TextShortcutTriggers(watchDoubleCopy: { watched.append($0) }, run: { runs.append($0) })
        triggers.doubleCopyPressed()
        triggers.apply([BuiltInTextShortcuts.cleanup])
        triggers.doubleCopyPressed()
        #expect(watched == [false])
        #expect(runs.isEmpty)

        var on = BuiltInTextShortcuts.cleanup
        on.isEnabled = true
        triggers.apply([on])
        triggers.doubleCopyPressed()
        #expect(watched == [false, true])
        #expect(runs == [BuiltInTextShortcuts.cleanupID])
    }

    // MARK: Selection helpers

    @Test func theCopyWinsOnlyWhenItIsTheSameText() {
        #expect(LiveSelectionAccess.richer(copied: "raz\n\ndwa", reported: "razdwa") == "raz\n\ndwa")
        #expect(LiveSelectionAccess.richer(copied: "coś innego", reported: "raz dwa") == "raz dwa")
        #expect(LiveSelectionAccess.richer(copied: nil, reported: "raz") == "raz")
    }

    @Test func aRangeOutsideTheValueGivesNothing() {
        #expect(LiveSelectionAccess.substring("Zażółć", NSRange(location: 2, length: 3)) == "żół")
        #expect(LiveSelectionAccess.substring("abc", NSRange(location: 2, length: 5)) == nil)
        #expect(LiveSelectionAccess.substring("abc", NSRange(location: 1, length: 0)) == nil)
    }

    @Test func aPasswordManagersClipboardIsNotRead() {
        let pasteboard = NSPasteboard(name: .init("com.captylo.app.tests.\(UUID().uuidString)"))
        defer { pasteboard.releaseGlobally() }
        pasteboard.clearContents()
        pasteboard.setString("tajne", forType: .string)
        #expect(SelectionReader.copiedText(on: pasteboard) == "tajne")
        pasteboard.setData(Data(), forType: SelectionReader.concealedType)
        #expect(SelectionReader.copiedText(on: pasteboard) == nil)
    }
}

struct TextShortcutResultTests {
    private func judge(_ original: String, _ answer: String, strict: Bool = true) -> TextShortcutResult {
        TextShortcutResult.judge(original: original, answer: answer, onlyFixesMistakes: strict)
    }

    @Test func fixesPassAndKeepTheWhitespaceAround() {
        #expect(judge("  czesc, zrobie to pozniej\n", "Cześć, zrobię to później.") == .replace("  Cześć, zrobię to później.\n"))
        #expect(judge("zolc", "żółć") == .replace("żółć"))
        #expect(judge("tojest ok", "To jest OK") == .replace("To jest OK"))
    }

    @Test func theSameTextIsNoChange() {
        #expect(judge("Cześć.\n", "Cześć.") == .unchanged)
    }

    @Test func anotherTextIsRefusedOnlyForTheCleanup() {
        let original = "czy mozesz mi jutro podeslac fakture za hosting"
        let answer = "Oczywiście! Proszę podać numer zamówienia."
        #expect(judge(original, answer) == .tooDifferent)
        #expect(judge(original, answer, strict: false) == .replace(answer))
        #expect(judge(original, "") == .tooDifferent)
    }

    @Test func typographyTheAuthorDidNotTypeGoesBack() {
        #expect(judge("raz - dwa trzy", "Raz \u{2013} dwa\u{00A0}trzy") == .replace("Raz - dwa trzy"))
        #expect(judge("raz \u{2013} dwa trzy", "Raz \u{2013} dwa trzy") == .replace("Raz \u{2013} dwa trzy"))
    }
}
