import SwiftUI

/// "Nowość": what ⌘C ⌘C does, on a before and after sample, and a button that turns it on. The
/// shortcut stays off unless the user presses "Włącz", because the selected text goes to the cloud.
@MainActor
struct WhatsNewView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let settings: AppSettings
    let openSettings: () -> Void
    let close: () -> Void

    @State private var isEnabled = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.bottom, 20)
            GlassPanel(spacing: 16) {
                sample
                ToolCaption("Zaznaczony tekst trafia do AI w chmurze tylko wtedy, gdy naciśniesz skrót. Działa w Captylo Pro albo z własnym kluczem.")
            }
            Spacer(minLength: 16)
            footer
        }
        .padding(.horizontal, 32)
        .padding(.top, 44)
        .padding(.bottom, 26)
        .frame(width: WhatsNewPresenter.windowSize.width, height: WhatsNewPresenter.windowSize.height)
        .animation(reduceMotion ? nil : GlassMotion.spring, value: isEnabled)
        .duskWindow(role: .sheet, extendsUnderTitleBar: true)
        .environment(\.windowBackgroundStyle, settings.windowBackground)
        .environment(\.windowTone, settings.windowTone)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            GlassBadge("Nowość", systemImage: "sparkles", tone: .accent)
            Text("Popraw tekst przez ⌘C ⌘C")
                .font(GlassFont.display(26))
                .foregroundStyle(GlassColor.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Text("Zaznacz swój tekst w dowolnej aplikacji i naciśnij ⌘C dwa razy. Captylo poprawi literówki, polskie znaki i przecinki, a potem podmieni tekst w tym samym miejscu.")
                .font(GlassFont.body)
                .foregroundStyle(GlassColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .glassTextShadow()
    }

    private var sample: some View {
        VStack(alignment: .leading, spacing: 12) {
            line("Przed", text: Text("czesc, zrobie to pozniej i dam znac"), color: GlassColor.textSecondary)
            HStack(spacing: 6) {
                ForEach(0..<2, id: \.self) { _ in
                    keycap
                }
            }
            .accessibilityHidden(true)
            line("Po", text: Text("Cześć, zrobię to później i dam znać."), color: GlassColor.textPrimary)
        }
    }

    private func line(_ label: LocalizedStringKey, text: Text, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(GlassFont.caption)
                .foregroundStyle(GlassColor.textSecondary)
            text
                .font(GlassFont.ui(16, .medium))
                .foregroundStyle(color)
        }
        .accessibilityElement(children: .combine)
    }

    private var keycap: some View {
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        return Text(verbatim: "⌘C")
            .font(GlassFont.ui(13, .semibold))
            .foregroundStyle(GlassColor.textPrimary)
            .padding(.horizontal, 9)
            .frame(height: 26)
            .background { shape.fill(Color.white.opacity(0.06)) }
            .overlay { shape.strokeBorder(GlassColor.rim(top: 0.22, bottom: 0.2), lineWidth: 1) }
    }

    private var footer: some View {
        HStack(spacing: 12) {
            if isEnabled {
                Label("Włączone. Zaznacz tekst i spróbuj.", systemImage: "checkmark.circle.fill")
                    .font(GlassFont.bodyMedium)
                    .foregroundStyle(GlassColor.textPrimary)
                    .glassTextShadow()
                Spacer(minLength: 0)
                Button("Gotowe", action: close)
                    .buttonStyle(.glass(.accent))
                    .keyboardShortcut(.defaultAction)
            } else {
                Button("Ustawienia", action: openSettings)
                    .buttonStyle(.glass(.neutral))
                Spacer(minLength: 0)
                Button("Nie teraz", action: close)
                    .buttonStyle(.glass(.neutral))
                    .keyboardShortcut(.cancelAction)
                Button("Włącz") {
                    WhatsNew.enable(settings)
                    isEnabled = true
                }
                .buttonStyle(.glass(.accent))
                .keyboardShortcut(.defaultAction)
            }
        }
    }
}
