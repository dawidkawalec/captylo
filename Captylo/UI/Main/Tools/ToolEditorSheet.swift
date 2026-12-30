import SwiftUI

/// Frame of an editor sheet (AI modes, text shortcuts): a fixed header and footer with the glass
/// panels scrolling between them over the dusk backdrop.
@MainActor
struct ToolEditorSheet<Header: View, Content: View, Footer: View>: View {
    @ViewBuilder var header: Header
    @ViewBuilder var content: Content
    @ViewBuilder var footer: Footer

    var body: some View {
        VStack(spacing: 0) {
            header
                .padding(.horizontal, 28)
                .padding(.top, 24)
                .padding(.bottom, 14)
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    content
                }
                .padding(.horizontal, 24)
                .padding(.top, 6)
                .padding(.bottom, 18)
            }
            .scrollContentBackground(.hidden)
            .mask {
                // Soft fade where the panels slide under the header and the footer.
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0),
                        .init(color: .black, location: 0.025),
                        .init(color: .black, location: 0.97),
                        .init(color: .clear, location: 1),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
            footer
                .padding(.horizontal, 28)
                .padding(.top, 10)
                .padding(.bottom, 20)
        }
        .frame(minWidth: 660, idealWidth: 680, maxWidth: 820, minHeight: 480, idealHeight: 680, maxHeight: 980)
        .background {
            DuskBackground(role: .sheet)
        }
        .environment(\.colorScheme, .dark)
        .foregroundStyle(GlassColor.textPrimary)
        .tint(GlassColor.accent)
    }
}
