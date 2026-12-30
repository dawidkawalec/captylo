import SwiftUI

/// "Testuj tryb" in the mode editor: a sample dictation (prefilled with a messy Polish sentence),
/// one call of the mode as it is being edited (`ModeTester`) and the model output with its time.
/// Without an OpenRouter key it says where to add one. The text shortcut editor uses it too, with
/// its own words and a typed sample (`Texts.shortcut`).
@MainActor
struct AIModeTestPanel: View {
    let mode: AIMode
    let tester: ModeTester
    let texts: Texts

    struct Texts {
        var title: LocalizedStringKey
        var caption: LocalizedStringKey
        var placeholder: LocalizedStringKey
        var sampleLabel: LocalizedStringKey
        var restoreHelp: LocalizedStringKey
        var sample: String

        static var mode: Texts {
            Texts(
                title: "Testuj tryb",
                caption: "Sprawdź tryb na przykładowym dyktacie, także przed zapisaniem zmian. Test używa modelu AI wybranego w Modelach.",
                placeholder: "Wpisz lub wklej przykładowy dyktat",
                sampleLabel: "Przykładowy dyktat",
                restoreHelp: "Przywróć przykładowy dyktat",
                sample: String(localized: "no to yyy jutro spotkanie o dziesiątej, trzeba przygotować ofertę dla klienta i zadzwonić do Marka, a i jeszcze faktura")
            )
        }

        static var shortcut: Texts {
            Texts(
                title: "Testuj skrót",
                caption: "Sprawdź skrót na przykładowym tekście, także przed zapisaniem zmian. Test używa modelu AI wybranego w Modelach.",
                placeholder: "Wpisz lub wklej przykładowy tekst",
                sampleLabel: "Przykładowy tekst",
                restoreHelp: "Przywróć przykładowy tekst",
                sample: String(localized: "hej, zrobie to pozniej bo teraz nie mam kiedy. daj znac czy piatek ci pasuje i czy mam cos przygotowac przed spotkaniem")
            )
        }
    }

    enum Phase: Equatable {
        case idle
        case running
        case finished(ModeTestResult)
        case failed(String)
    }

    @State private var sample: String
    @State private var phase: Phase = .idle
    @State private var task: Task<Void, Never>?

    init(mode: AIMode, tester: ModeTester, texts: Texts = .mode) {
        self.mode = mode
        self.tester = tester
        self.texts = texts
        _sample = State(initialValue: texts.sample)
    }

    private var sampleIsEmpty: Bool {
        sample.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        GlassPanel {
            GlassSectionHeader(texts.title, systemImage: "play.circle") {
                if sample != texts.sample {
                    Button {
                        sample = texts.sample
                    } label: {
                        Label("Przykład", systemImage: "arrow.uturn.backward")
                    }
                    .buttonStyle(.glass(.neutral, size: .small, shape: .capsule))
                    .help(Text(texts.restoreHelp))
                }
            }
            ToolCaption(texts.caption)

            TextField(texts.placeholder, text: $sample, axis: .vertical)
                .textFieldStyle(.plain)
                .font(GlassFont.body)
                .foregroundStyle(GlassColor.textPrimary)
                .lineLimit(2...5)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .glassSurface(.track, cornerRadius: GlassTokens.Radius.control, shadow: false)
                .accessibilityLabel(Text(texts.sampleLabel))

            HStack(spacing: 12) {
                Button {
                    run()
                } label: {
                    Label("Testuj", systemImage: "play.fill")
                }
                .buttonStyle(.glass(.neutral, size: .small, shape: .capsule))
                .disabled(phase == .running || sampleIsEmpty)
                if phase == .running {
                    ProgressView().controlSize(.small)
                    Text("Czekam na odpowiedź modelu...")
                        .font(GlassFont.caption)
                        .foregroundStyle(GlassColor.textSecondary)
                }
                Spacer(minLength: 0)
            }

            result
        }
        .onDisappear {
            task?.cancel()
        }
    }

    @ViewBuilder
    private var result: some View {
        switch phase {
        case .idle, .running:
            EmptyView()
        case .failed(let message):
            GlassCard {
                ToolStatusLine(text: message, tone: .error)
            }
            .transition(.opacity)
        case .finished(let outcome):
            GlassCard(spacing: 12) {
                HStack(spacing: 8) {
                    Text("Wynik")
                        .font(GlassFont.caption.weight(.semibold))
                        .foregroundStyle(GlassColor.textSecondary)
                    Spacer(minLength: 8)
                    GlassBadge(
                        title: Text("\(outcome.ms) ms"),
                        systemImage: "timer",
                        tone: outcome.exceedsModeDeadline ? .warning : .success
                    )
                    GlassBadge(title: Text(verbatim: outcome.model))
                }
                Text(verbatim: outcome.text)
                    .font(GlassFont.body)
                    .foregroundStyle(GlassColor.textPrimary)
                    .lineSpacing(3)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if outcome.exceedsModeDeadline {
                    ToolStatusLine(
                        text: String(localized: "To trwało dłużej niż limit trybu (\(AIMode.secondsLabel(mode.clampedDeadlineSeconds))). Przy dyktowaniu wkleiłby się surowy tekst."),
                        tone: .error
                    )
                }
            }
            .transition(.opacity)
        }
    }

    private func run() {
        task?.cancel()
        let mode = mode
        let sample = sample.trimmingCharacters(in: .whitespacesAndNewlines)
        let tester = tester
        withAnimation(GlassMotion.spring) {
            phase = .running
        }
        task = Task {
            let outcome = await tester.runDetailed(mode, sample: sample)
            guard !Task.isCancelled else { return }
            withAnimation(GlassMotion.spring) {
                switch outcome {
                case .success(let result):
                    phase = .finished(result)
                case .failure(let error):
                    phase = .failed(Self.message(for: error))
                }
            }
        }
    }

    static func message(for error: any Error) -> String {
        if let skip = error as? EnhancementSkip, skip == .noKey {
            // Shared with OpenRouterError, so the editor and Historia never say different things.
            return OpenRouterError.missingKeyMessage
        }
        return (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
    }
}
