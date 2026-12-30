import SwiftUI

/// The keys of a shortcut as a glass capsule, as tall as the buttons next to it; violet with a
/// soft glow while it listens for new ones (`HotkeyRecorderView`, `TextShortcutKeysField`).
@MainActor
struct ShortcutKeycap: View {
    let text: String
    let isCapturing: Bool
    let label: Text

    var body: some View {
        Text(verbatim: text)
            .font(.system(size: 15, weight: .semibold))
            .monospacedDigit()
            .foregroundStyle(GlassColor.textPrimary)
            .frame(minWidth: 96)
            .padding(.horizontal, 16)
            .frame(height: GlassTokens.Size.buttonHeightSmall)
            .glassSurface(
                .control,
                in: Capsule(),
                tint: isCapturing ? GlassColor.accent.opacity(0.45) : nil,
                shadow: false
            )
            .shadow(color: GlassColor.accent.opacity(isCapturing ? 0.55 : 0), radius: 12)
            .animation(GlassMotion.spring, value: isCapturing)
            .accessibilityLabel(label)
            .accessibilityValue(Text(verbatim: text))
    }
}
