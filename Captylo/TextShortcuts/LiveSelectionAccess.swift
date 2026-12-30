import AppKit

/// `SelectionAccessing` over Accessibility, with ⌘C where an app does not report its selection.
/// Every Accessibility call runs off the main actor behind a deadline, like in `EditWatcher`.
@MainActor
final class LiveSelectionAccess: SelectionAccessing {
    /// One look at the focused field.
    static let probeDeadline: Duration = .milliseconds(500)
    /// Electron and Chromium build their accessibility tree only when asked, a moment later: this
    /// many looks, this far apart.
    static let lazyAttempts = 4
    static let lazyDelay: Duration = .milliseconds(250)
    /// Time for the app to put the second ⌘C on the clipboard.
    static let copySettle: Duration = .milliseconds(120)

    private let output: TextOutput

    init(output: TextOutput) {
        self.output = output
    }

    /// The focused element and what it says about its selection.
    struct Probe: Sendable, Equatable {
        var isSecure = false
        var isEditable = false
        var range: NSRange?
        var text: String?
    }

    var frontmost: SelectionTarget? {
        guard let app = NSWorkspace.shared.frontmostApplication,
              app.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return nil }
        return SelectionTarget(pid: app.processIdentifier, bundleID: app.bundleIdentifier)
    }

    func read(_ target: SelectionTarget, afterCopy: Bool) async -> SelectionReading {
        if afterCopy {
            try? await Task.sleep(for: Self.copySettle)
            // The app itself marked what it copied as a secret.
            guard !SelectionReader.isConcealed() else { return .secure }
        }
        let (probe, isWebEngine) = await probe(target)
        if probe?.isSecure == true { return .secure }

        guard let probe, probe.isEditable else {
            if afterCopy { return .nothing }
            // A web page, a PDF, an app without Accessibility: the result goes to the clipboard.
            var text = Self.nonBlank(probe?.text)
            if text == nil {
                text = Self.nonBlank(await SelectionReader.copySelection(output: output))
            }
            return text.map { .text(SelectedText(text: $0, target: target)) } ?? .nothing
        }

        guard let range = probe.range else {
            // The field hides its selection: never paste over what we cannot see.
            guard !afterCopy, let text = Self.nonBlank(await SelectionReader.copySelection(output: output)) else { return .nothing }
            return .text(SelectedText(text: text, target: target))
        }
        guard range.length > 0, let reported = Self.nonBlank(probe.text) else { return .nothing }
        var text = reported
        if afterCopy {
            text = Self.richer(copied: SelectionReader.copiedText(), reported: reported)
        } else if isWebEngine {
            text = Self.richer(copied: await SelectionReader.copySelection(output: output), reported: reported)
        }
        return .text(SelectedText(text: text, target: target, field: .init(range: range, reported: reported)))
    }

    func isStillSelected(_ selected: SelectedText) async -> Bool {
        guard let field = selected.field, frontmost == selected.target else { return false }
        let pid = selected.target.pid
        let now = await EditWatcher.offMain(deadline: Self.probeDeadline) { Self.look(pid: pid) } ?? nil
        guard let now, now.isEditable else { return false }
        return now.range == field.range && now.text == field.reported
    }

    func waitForModifierRelease() async {
        await SelectionReader.waitForModifierRelease()
    }

    // MARK: - Probe

    /// Looks at the focused field, a few times when the app is still building its tree.
    private func probe(_ target: SelectionTarget) async -> (Probe?, isWebEngine: Bool) {
        let pid = target.pid
        let isChromium = EditWatcher.chromiumBundleIDs.contains(target.bundleID ?? "")
        let accepted = await EditWatcher.offMain(deadline: Self.probeDeadline) { () -> Bool in
            let manual = AXText.enableManualAccessibility(pid: pid)
            return isChromium ? AXText.enableEnhancedUserInterface(pid: pid) || manual : manual
        } ?? false
        let isWebEngine = isChromium || accepted
        var found: Probe?
        for attempt in 1...(isWebEngine ? Self.lazyAttempts : 1) {
            if attempt > 1 {
                try? await Task.sleep(for: Self.lazyDelay)
            }
            found = await EditWatcher.offMain(deadline: Self.probeDeadline) { Self.look(pid: pid) } ?? nil
            if let found, found.isSecure || found.isEditable { break }
        }
        return (found, isWebEngine)
    }

    /// Off the main actor: every line is a round trip to the other app.
    private nonisolated static func look(pid: pid_t) -> Probe? {
        guard let element = AXText.focusedElement(pid: pid) else { return nil }
        guard !AXText.isSecure(element) else { return Probe(isSecure: true) }
        let range = AXText.selection(of: element)
        var text = AXText.selectedText(of: element)
        if (text ?? "").isEmpty, let range, range.length > 0 {
            text = AXText.value(of: element).flatMap { Self.substring($0, range) }
        }
        return Probe(isEditable: AXText.isEditable(element), range: range, text: text)
    }

    // MARK: - Pure helpers

    nonisolated static func substring(_ value: String, _ range: NSRange) -> String? {
        let text = value as NSString
        guard range.location >= 0, range.length > 0, NSMaxRange(range) <= text.length else { return nil }
        return text.substring(with: range)
    }

    /// Web fields may report a selection without its line breaks, while the copied text has them:
    /// the copy wins when the two differ only in whitespace. Anything else on the clipboard is not
    /// our selection.
    nonisolated static func richer(copied: String?, reported: String) -> String {
        guard let copied else { return reported }
        func letters(_ text: String) -> String { text.filter { !$0.isWhitespace } }
        return letters(copied) == letters(reported) ? copied : reported
    }

    private nonisolated static func nonBlank(_ text: String?) -> String? {
        guard let text, !text.allSatisfy(\.isWhitespace) else { return nil }
        return text
    }
}
