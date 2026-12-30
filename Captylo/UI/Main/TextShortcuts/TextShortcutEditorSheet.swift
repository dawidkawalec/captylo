import SwiftUI

/// The glass sheet that edits one text shortcut: Nazwa, Ikona, Klawisze, Prompt and "Testuj
/// skrót" on the draft. Nothing is stored until Zapisz.
@MainActor
struct TextShortcutEditorSheet: View {
    let request: TextShortcutEditorRequest
    let settings: AppSettings
    let tap: HotkeyTap
    let tester: ModeTester

    @Environment(\.dismiss) private var dismiss
    @State private var draft: TextShortcut

    init(request: TextShortcutEditorRequest, settings: AppSettings, tap: HotkeyTap, tester: ModeTester) {
        self.request = request
        self.settings = settings
        self.tap = tap
        self.tester = tester
        _draft = State(initialValue: request.shortcut)
    }

    private var trimmedName: String {
        draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var promptIsEmpty: Bool {
        draft.prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// What is still missing before Zapisz, nil when nothing is.
    private var missing: String? {
        if trimmedName.isEmpty { return String(localized: "Podaj nazwę skrótu.") }
        if draft.trigger == nil { return String(localized: "Wybierz klawisze.") }
        if promptIsEmpty { return String(localized: "Prompt nie może być pusty.") }
        return nil
    }

    /// The shortcut that has these keys now and goes off when this one is saved.
    private var currentOwner: TextShortcut? {
        guard draft.isEnabled, let trigger = draft.trigger else { return nil }
        return settings.textShortcuts.first { $0.isEnabled && $0.id != draft.id && $0.trigger == trigger }
    }

    var body: some View {
        ToolEditorSheet {
            header
        } content: {
            settingsPanel
            promptPanel
            AIModeTestPanel(mode: draft.testMode, tester: tester, texts: .shortcut)
        } footer: {
            footer
        }
    }

    // MARK: Header and footer

    private var header: some View {
        HStack(spacing: 14) {
            GlassIconBadge(systemImage: draft.symbol, size: 44, tint: GlassColor.accent)
            VStack(alignment: .leading, spacing: 3) {
                Text(request.isNew ? "Nowy skrót" : "Edytuj skrót")
                    .font(GlassFont.display(20))
                    .foregroundStyle(GlassColor.textPrimary)
                // A new shortcut keeps its placeholder name until renamed: no "Nowy skrót" twice.
                Text(verbatim: trimmedName.isEmpty || (request.isNew && trimmedName == request.shortcut.name) ? " " : trimmedName)
                    .font(GlassFont.body)
                    .foregroundStyle(GlassColor.textSecondary)
                    .lineLimit(1)
            }
            .glassTextShadow()
            Spacer(minLength: 12)
            if draft.isBuiltIn {
                GlassBadge("Wbudowany", systemImage: "shippingbox")
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 12) {
            if let missing {
                ToolStatusLine(text: missing)
            }
            Spacer(minLength: 0)
            Button("Anuluj") {
                dismiss()
            }
            .buttonStyle(.glass(.neutral))
            .keyboardShortcut(.cancelAction)
            .frame(minWidth: 110)
            Button {
                var saved = draft
                saved.name = trimmedName
                withAnimation(GlassMotion.spring) {
                    settings.saveTextShortcut(saved)
                }
                dismiss()
            } label: {
                Label(request.isNew ? "Dodaj skrót" : "Zapisz", systemImage: "checkmark")
            }
            .buttonStyle(.glass(.accent))
            .keyboardShortcut("s", modifiers: .command)
            .disabled(missing != nil)
        }
    }

    // MARK: Panels

    private var settingsPanel: some View {
        GlassPanel(spacing: 6) {
            GlassRow("Nazwa", systemImage: "character.cursor.ibeam") {
                TextField("Nazwa skrótu", text: $draft.name)
                    .textFieldStyle(.glass)
                    .frame(maxWidth: 300)
            }
            GlassRowSeparator()
            VStack(alignment: .leading, spacing: 8) {
                GlassRow("Ikona", systemImage: "square.grid.2x2")
                AIModeSymbolGrid(selection: $draft.symbol)
                    .padding(.leading, GlassTokens.Size.rowIconColumn + 16)
                    .padding(.bottom, 8)
            }
            GlassRowSeparator()
            VStack(alignment: .leading, spacing: 8) {
                GlassRow("Klawisze", systemImage: "keyboard")
                Group {
                    TextShortcutKeysField(trigger: $draft.trigger, settings: settings, tap: tap)
                    if let currentOwner {
                        ToolStatusLine(text: String(localized: "Te klawisze ma teraz „\(currentOwner.name)”. Po zapisaniu tamten skrót się wyłączy."))
                    }
                }
                .padding(.leading, GlassTokens.Size.rowIconColumn + 16)
                .padding(.trailing, GlassTokens.Padding.rowHorizontal)
            }
            .padding(.bottom, 8)
        }
    }

    private var promptPanel: some View {
        GlassPanel {
            GlassSectionHeader("Prompt", systemImage: "text.quote") {
                if let shipped = draft.shippedVersion, shipped.prompt != draft.prompt {
                    Button {
                        draft.prompt = shipped.prompt
                    } label: {
                        Label("Przywróć oryginalny", systemImage: "arrow.uturn.backward")
                    }
                    .buttonStyle(.glass(.neutral, size: .small, shape: .capsule))
                }
            }
            ToolTextArea(text: $draft.prompt, minHeight: 170, maxHeight: 280, label: Text("Prompt"))
            ToolCaption(text: Text("Napisz, co AI ma zrobić z zaznaczonym tekstem, może być po polsku. Znacznik \(CleanupPrompt.dictionaryPlaceholder) zamienia się w listę słów ze Słownika. Zakończ poleceniem, by model zwrócił tylko wynik."))
        }
    }
}

extension TextShortcut {
    /// The shipped version of a built-in, nil for the user's own.
    var shippedVersion: TextShortcut? {
        builtInKey.flatMap(BuiltInTextShortcuts.shortcut(forKey:))
    }

    /// "Testuj skrót" runs the draft the way "Testuj tryb" runs a mode.
    var testMode: AIMode {
        AIMode(name: name, symbol: symbol, prompt: prompt, kind: .rewrite, deadlineSeconds: Double(Self.deadline.components.seconds))
    }
}
