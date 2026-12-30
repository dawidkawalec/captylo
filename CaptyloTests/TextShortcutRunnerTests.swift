import Foundation
import Testing
@testable import Captylo

/// `TextShortcutRunner` on fakes: what is read, when it pastes and when it only copies.
@MainActor
struct TextShortcutRunnerTests {
    private static let typed = "zrobie to pozniej"
    private static let fixed = "Zrobię to później."

    private static func selected(_ text: String = typed, editable: Bool = true) -> SelectedText {
        SelectedText(
            text: text,
            target: FakeSelection.target,
            field: editable ? .init(range: NSRange(location: 0, length: text.utf16.count), reported: text) : nil
        )
    }

    private static func combo(prompt: String = "Rewrite.") -> TextShortcut {
        TextShortcut(
            name: "Mój skrót",
            prompt: prompt,
            trigger: .combo(Hotkey(kind: .key, keyCode: 0x0E, flags: [.control, .option, .command])),
            isEnabled: true
        )
    }

    // MARK: Paste

    @Test func pastesTheAnswerOverTheSelection() async throws {
        let world = ShortcutWorld(reading: .text(Self.selected(" \(Self.typed)\n")), answer: Self.fixed)
        await world.runner.perform(BuiltInTextShortcuts.cleanup)

        #expect(world.selection.afterCopy == [true])
        #expect(world.enhancer.inputs == [Self.typed], "sent without the whitespace around it")
        let delivered = try #require(world.output.delivered.first)
        #expect(delivered.text == " \(Self.fixed)\n", "and pasted back with it")
        #expect(delivered.settings.keepsEdges)
        #expect(delivered.settings.restoreClipboard)
        #expect(world.output.copied.isEmpty)
        #expect(world.flushes == 1)
        #expect(world.toasts.progress == ["Poprawiam z AI · Oczyść tekst"])
        #expect(world.toasts.results == [.finish("Gotowe. ⌘Z cofa zmianę.")])
        #expect(!world.runner.isRunning)
    }

    @Test func sendsThePromptWithTheDictionaryAndItsDeadline() async throws {
        let world = ShortcutWorld(reading: .text(Self.selected()), answer: Self.fixed)
        await world.runner.perform(Self.combo(prompt: "Rewrite. Terms: {DICTIONARY}"))
        let job = try #require(world.enhancer.jobs.first)
        #expect(job.systemPrompt.contains("Captylo"))
        #expect(!job.systemPrompt.contains("{DICTIONARY}"))
        #expect(job.kind == .rewrite)
        #expect(job.deadline == .seconds(15))
        #expect(world.selection.afterCopy == [false])
    }

    // MARK: Clipboard instead of a paste

    @Test func aMovedSelectionGetsTheAnswerOnTheClipboard() async {
        let world = ShortcutWorld(reading: .text(Self.selected()), answer: Self.fixed)
        world.selection.stillSelected = false
        await world.runner.perform(BuiltInTextShortcuts.cleanup)
        #expect(world.output.delivered.isEmpty)
        #expect(world.output.copied == [Self.fixed])
        #expect(world.flushes == 0)
    }

    @Test func aTextThatCannotBeEditedGoesToTheClipboard() async {
        let world = ShortcutWorld(reading: .text(Self.selected(editable: false)), answer: "Done.")
        await world.runner.perform(Self.combo())
        #expect(world.output.delivered.isEmpty)
        #expect(world.output.copied == ["Done."])
        #expect(world.toasts.results == [.finish("Gotowe. Tekst jest w schowku, wklej go przez ⌘V.")])
    }

    @Test func aTakeThatStartedMeanwhileIsNeverPastedInto() async {
        let world = ShortcutWorld(reading: .text(Self.selected()), answer: Self.fixed)
        world.enhancer.onEnhance = { world.isBusy = true }
        await world.runner.perform(BuiltInTextShortcuts.cleanup)
        #expect(world.output.delivered.isEmpty)
        #expect(world.output.copied == [Self.fixed])
    }

    @Test func aFailedPasteIsReported() async {
        let world = ShortcutWorld(reading: .text(Self.selected()), answer: Self.fixed)
        world.output.result = .copiedOnly(reason: "x")
        await world.runner.perform(BuiltInTextShortcuts.cleanup)
        #expect(world.toasts.results == [.fail("Nie udało się podmienić tekstu. Gotowy tekst jest w schowku.")])
    }

    // MARK: The original stays

    @Test func anAnswerToTheMessageIsDropped() async {
        let world = ShortcutWorld(
            reading: .text(Self.selected("czy mozesz jutro wyslac mi te oferte")),
            answer: "Jasne, chętnie pomogę! Potrzebuję tylko więcej szczegółów."
        )
        await world.runner.perform(BuiltInTextShortcuts.cleanup)
        #expect(world.output.delivered.isEmpty && world.output.copied.isEmpty)
        #expect(world.toasts.results == [.fail("AI odpowiedziała innym tekstem. Zaznaczony tekst został bez zmian.")])
    }

    @Test func theUsersOwnPromptMayAnswerWithAnything() async {
        let world = ShortcutWorld(reading: .text(Self.selected("czy mozesz jutro")), answer: "Could you do it tomorrow?")
        await world.runner.perform(Self.combo())
        #expect(world.output.delivered.map(\.text) == ["Could you do it tomorrow?"])
    }

    @Test func anUnchangedTextIsNotPasted() async {
        let world = ShortcutWorld(reading: .text(Self.selected(Self.fixed)), answer: Self.fixed)
        await world.runner.perform(BuiltInTextShortcuts.cleanup)
        #expect(world.output.delivered.isEmpty && world.output.copied.isEmpty)
        #expect(world.toasts.results == [.finish("Bez zmian, tekst jest w porządku.")])
    }

    @Test func aFailedCallSaysWhyAndChangesNothing() async throws {
        let world = ShortcutWorld(reading: .text(Self.selected()), outcome: .failed(.quotaExceeded, ms: 10))
        await world.runner.perform(BuiltInTextShortcuts.cleanup)
        #expect(world.output.delivered.isEmpty && world.output.copied.isEmpty)
        #expect(world.toasts.results == [.fail("Limit AI w tym miesiącu jest wyczerpany. Zaznaczony tekst został bez zmian.")])
    }

    @Test func withoutAIAccessItOffersPro() async throws {
        let world = ShortcutWorld(reading: .text(Self.selected()), outcome: .skipped(.noKey))
        await world.runner.perform(BuiltInTextShortcuts.cleanup)
        #expect(world.toasts.results == [.offer(ProOffer.trial.buttonTitle)])
        world.toasts.offerAction?()
        #expect(world.accountOpened == 1)
    }

    // MARK: Nothing to do

    @Test(arguments: [SelectionReading.nothing, .secure])
    func doubleCopyIsSilentWithoutAText(reading: SelectionReading) async {
        let world = ShortcutWorld(reading: reading, answer: Self.fixed)
        await world.runner.perform(BuiltInTextShortcuts.cleanup)
        #expect(world.enhancer.inputs.isEmpty)
        #expect(world.toasts.isEmpty)
    }

    @Test(arguments: [SelectionReading.nothing, .secure])
    func aComboSaysWhyNothingHappened(reading: SelectionReading) async {
        let world = ShortcutWorld(reading: reading, answer: Self.fixed)
        await world.runner.perform(Self.combo())
        #expect(world.enhancer.inputs.isEmpty)
        #expect(world.toasts.infos.count == 1)
    }

    @Test func anExcludedAppIsNeverRead() async {
        let world = ShortcutWorld(reading: .text(Self.selected()), answer: Self.fixed)
        world.isExcluded = true
        await world.runner.perform(BuiltInTextShortcuts.cleanup)
        #expect(world.selection.afterCopy.isEmpty)
        #expect(world.toasts.isEmpty)
        await world.runner.perform(Self.combo())
        #expect(world.selection.afterCopy.isEmpty)
        #expect(world.toasts.infos.count == 1)
    }

    @Test func aTooLongTextIsNotSent() async {
        let world = ShortcutWorld(
            reading: .text(Self.selected(String(repeating: "a", count: TextShortcutRunner.maxLength + 1))),
            answer: Self.fixed
        )
        await world.runner.perform(BuiltInTextShortcuts.cleanup)
        #expect(world.enhancer.inputs.isEmpty)
        #expect(world.toasts.infos.count == 1)
    }

    @Test func itWaitsForATakeThatIsBeingDropped() async {
        // Right ⌘ as the dictation hotkey: its ⌘C starts a take that ends a moment later.
        let world = ShortcutWorld(reading: .text(Self.selected()), answer: Self.fixed)
        world.isBusy = true
        Task {
            try? await Task.sleep(for: .milliseconds(60))
            world.isBusy = false
        }
        await world.runner.perform(BuiltInTextShortcuts.cleanup)
        #expect(world.output.delivered.count == 1)
    }

    @Test func aSecondPressWhileRunningDoesNothing() async {
        let world = ShortcutWorld(reading: .text(Self.selected()), answer: Self.fixed)
        world.enhancer.onEnhance = {
            #expect(world.runner.isRunning)
            await world.runner.perform(BuiltInTextShortcuts.cleanup)
        }
        await world.runner.perform(BuiltInTextShortcuts.cleanup)
        #expect(world.enhancer.inputs.count == 1)
        #expect(world.output.delivered.count == 1)
    }
}

// MARK: - Fakes

@MainActor
private final class ShortcutWorld {
    let selection = FakeSelection()
    let enhancer = FakeShortcutEnhancer()
    let output = FakeShortcutOutput()
    let toasts = FakeShortcutToasts()
    var isBusy = false
    var isExcluded = false
    var flushes = 0
    var accountOpened = 0
    private(set) var runner: TextShortcutRunner!

    convenience init(reading: SelectionReading, answer: String) {
        self.init(reading: reading, outcome: .enhanced(text: answer, ms: 5, model: "m"))
    }

    init(reading: SelectionReading, outcome: EnhancementOutcome) {
        selection.reading = reading
        enhancer.outcome = outcome
        runner = TextShortcutRunner(services: .init(
            selection: selection,
            enhancer: enhancer,
            output: output,
            toasts: toasts,
            vocabulary: { ["Captylo"] },
            isTrusted: { true },
            isExcluded: { [unowned self] _ in isExcluded },
            isBusy: { [unowned self] in isBusy },
            willPaste: { [unowned self] in flushes += 1 },
            proOffer: { .trial },
            openAccount: { [unowned self] in accountOpened += 1 }
        ))
    }
}

@MainActor
private final class FakeSelection: SelectionAccessing {
    static let target = SelectionTarget(pid: 42, bundleID: "com.example.chat")

    var reading: SelectionReading = .nothing
    var stillSelected = true
    var afterCopy: [Bool] = []

    var frontmost: SelectionTarget? { Self.target }

    func read(_ target: SelectionTarget, afterCopy: Bool) async -> SelectionReading {
        self.afterCopy.append(afterCopy)
        return reading
    }

    func isStillSelected(_ selected: SelectedText) async -> Bool { stillSelected }
    func waitForModifierRelease() async {}
}

@MainActor
private final class FakeShortcutEnhancer: TextEnhancing {
    var outcome: EnhancementOutcome = .skipped(.noKey)
    var inputs: [String] = []
    var jobs: [EnhancementJob] = []
    var onEnhance: @MainActor () async -> Void = {}

    nonisolated func enhance(_ raw: String, job: EnhancementJob) async -> EnhancementOutcome {
        await answer(raw, job)
    }

    private func answer(_ raw: String, _ job: EnhancementJob) async -> EnhancementOutcome {
        inputs.append(raw)
        jobs.append(job)
        await onEnhance()
        return outcome
    }

    nonisolated func prewarm() async {}
}

@MainActor
private final class FakeShortcutOutput: TextDelivering {
    var result: OutputResult = .pasted
    var delivered: [(text: String, settings: OutputSettings)] = []
    var copied: [String] = []

    func deliver(_ text: String, _ settings: OutputSettings) async -> OutputResult {
        delivered.append((text, settings))
        return result
    }

    func copy(_ text: String) { copied.append(text) }
}

@MainActor
private final class FakeShortcutToasts: ToastPresenting {
    enum Result: Equatable {
        case finish(String)
        case fail(String)
        case offer(String)
    }

    var infos: [String] = []
    var errors: [String] = []
    var progress: [String] = []
    var results: [Result] = []
    var offerAction: (@MainActor () -> Void)?

    var isEmpty: Bool { infos.isEmpty && errors.isEmpty && progress.isEmpty && results.isEmpty }

    func showInfo(_ message: String) { infos.append(message) }
    func showError(_ message: String) { errors.append(message) }
    func showAction(message: String, buttonTitle: String, action: @escaping @MainActor () -> Void) {}

    func showProgress(_ message: String) -> any ToastProgress {
        progress.append(message)
        return Handle(toasts: self)
    }

    private final class Handle: ToastProgress {
        let toasts: FakeShortcutToasts
        init(toasts: FakeShortcutToasts) { self.toasts = toasts }

        func finish(_ message: String) { toasts.results.append(.finish(message)) }
        func fail(_ message: String) { toasts.results.append(.fail(message)) }
        func offer(message: String, buttonTitle: String, action: @escaping @MainActor () -> Void) {
            toasts.results.append(.offer(buttonTitle))
            toasts.offerAction = action
        }
    }
}
