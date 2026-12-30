import SwiftUI

/// "Klawisze" in the shortcut editor: the current keys, "Zmień" (captures a combo, like
/// `HotkeyRecorderView`) and the ready-made ⌘C ⌘C. A ⌘C pressed while capturing means ⌘C ⌘C too:
/// alone it is never a shortcut.
@MainActor
struct TextShortcutKeysField: View {
    @Binding var trigger: TextShortcutTrigger?
    let settings: AppSettings
    let tap: HotkeyTap

    @State private var capture = HotkeyCaptureModel()

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                ShortcutKeycap(text: keycap, isCapturing: capture.isCapturing, label: Text("Klawisze"))
                Button {
                    capture.isCapturing ? endCapture() : beginCapture()
                } label: {
                    if capture.isCapturing {
                        Label("Anuluj", systemImage: "xmark")
                    } else {
                        Label("Zmień", systemImage: "record.circle")
                    }
                }
                .buttonStyle(.glass(.neutral, size: .small, shape: .capsule))
                if trigger != .doubleCopy {
                    Button {
                        endCapture()
                        trigger = .doubleCopy
                    } label: {
                        Text("Użyj \(TextShortcutTrigger.doubleCopy.displayName)")
                    }
                    .buttonStyle(.glass(.neutral, size: .small, shape: .capsule))
                    .help(Text("Dwa szybkie ⌘C"))
                }
            }
            if let error = capture.errorText {
                ToolStatusLine(text: error, tone: .error)
            }
            ToolCaption(text: hint)
        }
        .onDisappear {
            endCapture()
        }
    }

    private var keycap: String {
        if capture.isCapturing {
            return capture.preview?.displayName ?? String(localized: "Naciśnij skrót...")
        }
        return trigger?.displayName ?? String(localized: "Brak")
    }

    private var hint: Text {
        if capture.isCapturing {
            return Text("Naciśnij nowy skrót. Esc anuluje.")
        }
        switch trigger {
        case .doubleCopy:
            return Text("Dwa szybkie ⌘C. Działa tylko tam, gdzie możesz pisać, więc zwykłe kopiowanie ze stron i dokumentów nic nie uruchomi.")
        case .combo:
            return Text("Działa w każdej aplikacji. Gdy zaznaczonego tekstu nie da się podmienić, wynik trafia do schowka.")
        case nil:
            return Text("Kliknij Zmień i naciśnij klawisze, np. ⌃⌥⌘E, albo wybierz ⌘C ⌘C.")
        }
    }

    // MARK: Capture

    /// The global tap is paused meanwhile, so the dictation hotkey can be named here too.
    private func beginCapture() {
        capture.errorText = nil
        tap.setHotkey(nil)
        capture.begin { outcome in
            switch outcome {
            case .captured(let hotkey): commit(hotkey == Self.copy ? .doubleCopy : .combo(hotkey))
            case .cancelled: endCapture()
            }
        }
    }

    private static var copy: Hotkey {
        Hotkey(kind: .key, keyCode: KeyboardLayout.keyCodeForC(), flags: .command)
    }

    private func endCapture() {
        capture.errorText = nil
        guard capture.isCapturing else { return }
        capture.end()
        tap.setHotkey(settings.hotkey)
    }

    /// On a validation error the capture stays open for another try.
    private func commit(_ captured: TextShortcutTrigger) {
        if let error = TextShortcutTrigger.validate(captured, dictation: settings.hotkey) {
            capture.errorText = error
            capture.restart()
            return
        }
        endCapture()
        trigger = captured
    }
}
