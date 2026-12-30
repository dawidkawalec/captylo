import SwiftUI

/// One text shortcut in the settings list: symbol, name, its keys, the switch and the "..." menu
/// (Edytuj, Duplikuj, Usuń; also the context menu).
@MainActor
struct TextShortcutRow: View {
    struct Actions {
        var edit: () -> Void
        var duplicate: () -> Void
        var delete: () -> Void
    }

    let shortcut: TextShortcut
    /// Its combo is taken by another app, so it does nothing although it is on.
    let isUnavailable: Bool
    @Binding var isEnabled: Bool
    let actions: Actions

    var body: some View {
        HStack(spacing: 12) {
            GlassIconBadge(systemImage: shortcut.symbol, size: GlassTokens.Size.rowBadge)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: shortcut.name)
                    .font(GlassFont.rowTitle)
                    .foregroundStyle(GlassColor.textPrimary)
                    .lineLimit(1)
                if isUnavailable {
                    ToolStatusLine(text: String(localized: "Te klawisze zajmuje inna aplikacja. Wybierz inne."), tone: .error)
                } else if let subtitle {
                    subtitle
                        .font(GlassFont.rowSubtitle)
                        .foregroundStyle(GlassColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .glassTextShadow()
            .frame(maxWidth: .infinity, alignment: .leading)
            GlassBadge(title: keys)
            Toggle(isOn: $isEnabled) {
                Text(verbatim: shortcut.name)
            }
            .toggleStyle(.glassSwitch)
            .labelsHidden()
            menu
        }
        .padding(.horizontal, GlassTokens.Padding.rowHorizontal)
        .frame(minHeight: GlassTokens.Size.rowMinHeight)
        .contentShape(Rectangle())
        .contextMenu { menuItems }
    }

    private var keys: Text {
        shortcut.trigger.map { Text(verbatim: $0.displayName) } ?? Text("Bez klawiszy")
    }

    /// Says what the built-in does; the user's own are known by their names.
    private var subtitle: Text? {
        shortcut.onlyFixesMistakes ? Text("Poprawia literówki, polskie znaki i interpunkcję. Słowa zostają Twoje.") : nil
    }

    private var menu: some View {
        Menu {
            menuItems
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.85))
                .frame(width: 30, height: 30)
                .background {
                    Circle().fill(Color.white.opacity(GlassTokens.Opacity.control))
                }
                .overlay {
                    Circle().strokeBorder(GlassColor.rim(top: 0.32, bottom: 0.06), lineWidth: GlassTokens.Size.rimWidth)
                }
                .contentShape(Circle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(Text("Więcej"))
        .accessibilityLabel(Text("Opcje skrótu \(shortcut.name)"))
    }

    @ViewBuilder
    private var menuItems: some View {
        Button {
            actions.edit()
        } label: {
            Label("Edytuj", systemImage: "pencil")
        }
        Button {
            actions.duplicate()
        } label: {
            Label("Duplikuj", systemImage: "plus.square.on.square")
        }
        if !shortcut.isBuiltIn {
            Divider()
            Button(role: .destructive) {
                actions.delete()
            } label: {
                Label("Usuń", systemImage: "trash")
            }
        }
    }
}
