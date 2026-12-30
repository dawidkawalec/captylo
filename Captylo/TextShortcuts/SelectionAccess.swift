import AppKit

/// The app a text shortcut works in.
struct SelectionTarget: Sendable, Equatable {
    var pid: pid_t
    var bundleID: String?
}

/// Text selected in another app.
struct SelectedText: Sendable, Equatable {
    /// The selection as its field reports it, to recognise it again before pasting.
    struct Field: Sendable, Equatable {
        var range: NSRange
        var reported: String
    }

    var text: String
    var target: SelectionTarget
    /// Nil when the text cannot be replaced in place: it is not in an editable field, or the app
    /// does not say what is selected (some code editors copy a whole line with nothing selected).
    var field: Field?
}

enum SelectionReading: Sendable, Equatable {
    case text(SelectedText)
    case nothing
    /// A password field.
    case secure
}

/// Reads the selection of the frontmost app for `TextShortcutRunner` (faked in tests).
@MainActor
protocol SelectionAccessing: AnyObject {
    /// The frontmost app, unless it is Captylo itself.
    var frontmost: SelectionTarget? { get }
    /// What is selected in `target`. `afterCopy`: the user has just pressed ⌘C ⌘C, so the text is
    /// also on the clipboard, and only an editable field counts.
    func read(_ target: SelectionTarget, afterCopy: Bool) async -> SelectionReading
    /// The same text is still selected in the same app, so a paste replaces exactly that.
    func isStillSelected(_ selected: SelectedText) async -> Bool
    /// Waits for the shortcut's keys to be let go before a paste.
    func waitForModifierRelease() async
}
