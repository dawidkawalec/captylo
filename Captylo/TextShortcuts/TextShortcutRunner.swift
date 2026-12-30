import Foundation

/// Runs one text shortcut: reads the selection, sends it with the shortcut's prompt and pastes
/// the answer over it. Whenever the paste could land somewhere else (another app, a moved
/// cursor, a text that cannot be edited) the answer goes to the clipboard instead. Nothing is
/// saved: no history, no statistics, no learning, and the log gets lengths only.
///
/// ⌘C ⌘C is also something people do without thinking of Captylo, so until there is a text to
/// send it never says why nothing happened. A combo always answers.
@MainActor
final class TextShortcutRunner {
    struct Services {
        var selection: any SelectionAccessing
        var enhancer: any TextEnhancing
        var output: any TextDelivering
        var toasts: any ToastPresenting
        var vocabulary: () -> [String]
        var isTrusted: () -> Bool
        /// Password managers, terminals and the user's own list ("Wykluczone aplikacje").
        var isExcluded: (String?) -> Bool
        /// A take or "Popraw" is using the clipboard and the cursor.
        var isBusy: () -> Bool
        /// Right before our paste: the learning watcher must not take it for the user's edit.
        var willPaste: () -> Void
        var proOffer: () -> ProOffer
        var openAccount: @MainActor () -> Void
    }

    /// Longest selection in characters: about two pages, what comes back within the deadline.
    static let maxLength = 5000
    /// Right ⌘ may be the dictation hotkey: its ⌘C starts a take that is dropped a moment later.
    static let idleWait: Duration = .milliseconds(800)

    private let services: Services
    private(set) var isRunning = false

    init(services: Services) {
        self.services = services
    }

    /// One at a time: a second press waits for nobody and does nothing.
    func run(_ shortcut: TextShortcut) {
        Task { await perform(shortcut) }
    }

    func perform(_ shortcut: TextShortcut) async {
        guard !isRunning else { return }
        isRunning = true
        defer { isRunning = false }

        guard let selected = await selectedText(for: shortcut) else { return }
        let progress = services.toasts.showProgress(String(localized: "Poprawiam z AI · \(shortcut.name)"))
        let original = selected.text.trimmingCharacters(in: .whitespacesAndNewlines)
        let outcome = await services.enhancer.enhance(original, job: shortcut.job(vocabulary: services.vocabulary()))
        guard let answer = outcome.text else {
            report(outcome, in: progress)
            return
        }

        switch TextShortcutResult.judge(original: selected.text, answer: answer, onlyFixesMistakes: shortcut.onlyFixesMistakes) {
        case .unchanged:
            progress.finish(String(localized: "Bez zmian, tekst jest w porządku."))
        case .tooDifferent:
            Log.enhancement.notice("Text shortcut: the answer reads like another text, dropped")
            progress.fail(String(localized: "AI odpowiedziała innym tekstem. Zaznaczony tekst został bez zmian."))
        case .replace(let text):
            await put(text, over: selected, progress: progress)
        }
    }

    // MARK: - Reading

    /// The text to send, or nil when there is nothing to do (said out loud only for a combo).
    private func selectedText(for shortcut: TextShortcut) async -> SelectedText? {
        let afterCopy = shortcut.trigger == .doubleCopy
        func explain(_ message: String) {
            if !afterCopy {
                services.toasts.showInfo(message)
            }
        }

        guard services.isTrusted() else {
            if !afterCopy {
                services.toasts.showError(String(localized: "Skróty do zaznaczonego tekstu potrzebują uprawnienia Dostępność."))
            }
            return nil
        }
        guard await becomesIdle() else {
            explain(String(localized: "Skończ dyktowanie i spróbuj ponownie."))
            return nil
        }
        guard let target = services.selection.frontmost else { return nil }
        guard !services.isExcluded(target.bundleID) else {
            explain(String(localized: "Ta aplikacja jest wykluczona, Captylo nie czyta z niej tekstu."))
            return nil
        }
        switch await services.selection.read(target, afterCopy: afterCopy) {
        case .secure:
            explain(String(localized: "Captylo nie czyta pól z hasłem."))
            return nil
        case .nothing:
            explain(String(localized: "Najpierw zaznacz tekst."))
            return nil
        case .text(let selected):
            guard selected.text.count <= Self.maxLength else {
                let limit = Self.maxLength.formatted(.number.locale(AppLocale.current))
                services.toasts.showInfo(String(localized: "Zaznacz krótszy fragment, najwyżej \(limit) znaków."))
                return nil
            }
            return selected
        }
    }

    private func becomesIdle() async -> Bool {
        let clock = ContinuousClock()
        let deadline = clock.now + Self.idleWait
        while services.isBusy(), clock.now < deadline {
            try? await Task.sleep(for: .milliseconds(25))
        }
        return !services.isBusy()
    }

    // MARK: - Result

    private func put(_ text: String, over selected: SelectedText, progress: any ToastProgress) async {
        guard selected.field != nil else {
            services.output.copy(text)
            progress.finish(String(localized: "Gotowe. Tekst jest w schowku, wklej go przez ⌘V."))
            return
        }
        await services.selection.waitForModifierRelease()
        // The check comes last: the paste follows it at once.
        guard await becomesIdle(), await services.selection.isStillSelected(selected), !services.isBusy() else {
            services.output.copy(text)
            progress.finish(String(localized: "Zaznaczenie się zmieniło. Gotowy tekst jest w schowku, wklej go przez ⌘V."))
            return
        }
        services.willPaste()
        // The clipboard always comes back, whatever "Przywracaj schowek" says about dictation:
        // after ⌘C ⌘C it holds the original text.
        var settings = OutputSettings(restoreClipboard: true)
        settings.keepsEdges = true
        switch await services.output.deliver(text, settings) {
        case .pasted:
            progress.finish(String(localized: "Gotowe. ⌘Z cofa zmianę."))
        case .copiedOnly:
            progress.fail(String(localized: "Nie udało się podmienić tekstu. Gotowy tekst jest w schowku."))
        }
        Log.enhancement.info("Text shortcut done (\(selected.text.count) -> \(text.count) chars)")
    }

    private func report(_ outcome: EnhancementOutcome, in progress: any ToastProgress) {
        if outcome == .skipped(.noKey) {
            let offer = services.proOffer()
            guard offer != .none else {
                progress.fail(OpenRouterError.missingKeyMessage)
                return
            }
            progress.offer(
                message: String(localized: "Skróty do tekstu działają na AI: w Captylo Pro albo z własnym kluczem."),
                buttonTitle: offer.buttonTitle,
                action: services.openAccount
            )
            return
        }
        let reason = outcome.errorMessage ?? OpenRouterError.decoding.errorDescription ?? ""
        progress.fail(String(localized: "\(reason) Zaznaczony tekst został bez zmian."))
    }
}
