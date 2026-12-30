import SwiftUI

/// "Skróty do zaznaczonego tekstu" in Ustawienia > Podstawowe: the built-in "Oczyść tekst" and
/// the user's own, each with its keys and a switch (all off until the user turns one on), and
/// "Dodaj skrót". Editing happens in `TextShortcutEditorSheet`.
@MainActor
struct TextShortcutsPanel: View {
    let settings: AppSettings
    let triggers: TextShortcutTriggers
    let tap: HotkeyTap
    let tester: ModeTester
    /// The design preview opens the editor right away (`CAPTYLO_PREVIEW_SHORTCUT`).
    var opensEditor = false

    @State private var editor: TextShortcutEditorRequest?
    @State private var pendingDelete: TextShortcut?

    var body: some View {
        let shortcuts = settings.textShortcuts

        GlassPanel(spacing: 6) {
            GlassSectionHeader("Skróty do zaznaczonego tekstu", systemImage: "text.badge.star") {
                Button {
                    editor = TextShortcutEditorRequest(shortcut: .newCustom(), isNew: true)
                } label: {
                    Label("Dodaj skrót", systemImage: "plus")
                }
                .buttonStyle(.glass(.neutral, size: .small, shape: .capsule))
            }
            .padding(.horizontal, GlassTokens.Padding.rowHorizontal)
            .padding(.top, 2)
            ToolCaption("Zaznacz tekst w dowolnej aplikacji i naciśnij klawisze, a AI poprawi go albo przerobi i podmieni w tym samym miejscu. Zaznaczony tekst trafia wtedy do AI w chmurze, a pogrubienia, linki i inne formatowanie znikają. ⌘Z cofa zmianę.")
                .padding(.horizontal, GlassTokens.Padding.rowHorizontal)
                .padding(.bottom, 4)

            ForEach(shortcuts) { shortcut in
                TextShortcutRow(
                    shortcut: shortcut,
                    isUnavailable: triggers.unavailable.contains(shortcut.id),
                    isEnabled: Binding(
                        get: { shortcut.isEnabled },
                        set: { setEnabled($0, shortcut) }
                    ),
                    actions: .init(
                        edit: { editor = TextShortcutEditorRequest(shortcut: shortcut, isNew: false) },
                        duplicate: { editor = TextShortcutEditorRequest(shortcut: shortcut.duplicated(), isNew: true) },
                        delete: { pendingDelete = shortcut }
                    )
                )
            }
        }
        .animation(GlassMotion.spring, value: shortcuts.map(\.id))
        .onAppear {
            if opensEditor, editor == nil, let shortcut = shortcuts.last {
                editor = TextShortcutEditorRequest(shortcut: shortcut, isNew: false)
            }
        }
        .sheet(item: $editor) { request in
            TextShortcutEditorSheet(request: request, settings: settings, tap: tap, tester: tester)
        }
        .alert(
            pendingDelete.map { Text("Usunąć skrót „\($0.name)”?") } ?? Text(verbatim: ""),
            isPresented: Binding(
                get: { pendingDelete != nil },
                set: { if !$0 { pendingDelete = nil } }
            ),
            presenting: pendingDelete
        ) { shortcut in
            Button("Usuń", role: .destructive) {
                settings.deleteTextShortcut(id: shortcut.id)
                pendingDelete = nil
            }
            Button("Anuluj", role: .cancel) {
                pendingDelete = nil
            }
        } message: { _ in
            Text("Tego nie da się cofnąć.")
        }
    }

    /// A shortcut without keys cannot be on: its switch opens the editor instead.
    private func setEnabled(_ isEnabled: Bool, _ shortcut: TextShortcut) {
        guard !isEnabled || shortcut.trigger != nil else {
            editor = TextShortcutEditorRequest(shortcut: shortcut, isNew: false)
            return
        }
        withAnimation(GlassMotion.selection) {
            settings.setTextShortcut(id: shortcut.id, isEnabled: isEnabled)
        }
    }
}

/// Opens the shortcut editor: a saved shortcut (Edytuj) or a new, still unsaved one (Dodaj skrót,
/// Duplikuj; added only on Zapisz).
struct TextShortcutEditorRequest: Identifiable, Sendable {
    let id = UUID()
    var shortcut: TextShortcut
    var isNew: Bool
}
