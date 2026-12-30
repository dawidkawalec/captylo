import AppKit

/// The text selected in the frontmost app, for "Popraw" (⌃⌥⌘P). Accessibility first (no
/// clipboard traffic); apps that do not report `AXSelectedText` (Electron editors) get a
/// synthetic Cmd+C, and the user's clipboard is put back right after.
@MainActor
enum SelectionReader {
    /// How long the Accessibility read may take before falling back to Cmd+C.
    static let readDeadline: Duration = .milliseconds(300)
    /// How long the app has to answer Cmd+C.
    static let copyWait: Duration = .milliseconds(400)
    /// How long to wait for the shortcut's modifier keys to be let go before Cmd+C.
    static let modifierWait: Duration = .milliseconds(600)

    static func read(from app: NSRunningApplication, output: TextOutput) async -> String? {
        guard AXIsProcessTrusted() else { return nil }
        let pid = app.processIdentifier
        let viaAX = await EditWatcher.offMain(deadline: readDeadline) { () -> String? in
            AXText.enableManualAccessibility(pid: pid)
            guard let element = AXText.focusedElement(pid: pid) else { return nil }
            return AXText.selectedText(of: element)
        } ?? nil
        if let viaAX, !viaAX.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return viaAX
        }
        return await copySelection(output: output)
    }

    /// Cmd+C, then the user's clipboard as it was (`TextOutput.takeOverClipboard`, so a restore
    /// still pending after a dictation is honored). Nil when the app copied nothing in `copyWait`.
    static func copySelection(output: TextOutput, pasteboard: NSPasteboard = .general) async -> String? {
        await waitForModifierRelease()
        let clock = ContinuousClock()
        let snapshot = output.takeOverClipboard()
        let before = pasteboard.changeCount
        guard await KeySynth.copyCommand() else {
            snapshot.restore(to: pasteboard)
            return nil
        }
        let deadline = clock.now + copyWait
        while pasteboard.changeCount == before, clock.now < deadline {
            try? await Task.sleep(for: .milliseconds(25))
        }
        guard pasteboard.changeCount != before else {
            snapshot.restore(to: pasteboard)
            return nil
        }
        let text = copiedText(on: pasteboard)
        snapshot.restore(to: pasteboard)
        return text
    }

    /// The plain text on the clipboard; nil when its app marked it as a secret (password managers).
    static func copiedText(on pasteboard: NSPasteboard = .general) -> String? {
        isConcealed(pasteboard) ? nil : pasteboard.string(forType: .string)
    }

    static func isConcealed(_ pasteboard: NSPasteboard = .general) -> Bool {
        pasteboard.types?.contains(concealedType) == true
    }

    static let concealedType = NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType")

    /// The keys of the shortcut (⌃⌥ of ⌃⌥⌘P) may still be held when we post ⌘C or ⌘V; some apps
    /// read the live modifier state, not the event's. Waits at most `modifierWait`.
    static func waitForModifierRelease() async {
        let clock = ContinuousClock()
        let deadline = clock.now + modifierWait
        let held: CGEventFlags = [.maskControl, .maskAlternate, .maskCommand, .maskShift]
        while !CGEventSource.flagsState(.combinedSessionState).intersection(held).isEmpty, clock.now < deadline {
            try? await Task.sleep(for: .milliseconds(20))
        }
    }
}
