import AppKit
import SwiftUI
import TallerCore

/// Hoja de atajos (⌘/): los grupos de `KeyboardShortcutCatalog` en dos columnas. Esc o un clic fuera la cierran.
struct ShortcutsSheet: View {
    let actions: AppActions

    @State private var keyMonitor = PaletteKeyMonitor()

    private var columns: (left: [ShortcutGroup], right: [ShortcutGroup]) {
        let groups = KeyboardShortcutCatalog.groups
        let half = (groups.count + 1) / 2
        return (Array(groups.prefix(half)), Array(groups.dropFirst(half)))
    }

    var body: some View {
        ZStack(alignment: .top) {
            Theme.scrim
                .contentShape(Rectangle())
                .onTapGesture { close() }
                .accessibilityHidden(true)

            card
                .padding(.top, 100)
                .padding(.horizontal, 16)
        }
        .onAppear {
            keyMonitor.start(window: actions.window.mainWindowRef ?? NSApp.keyWindow) { key in
                guard key == .escape else { return false }
                close()
                return true
            }
        }
        .onDisappear { keyMonitor.stop() }
    }

    private var card: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Atajos de teclado")
                    .font(Theme.chrome(15, .semibold))
                    .foregroundStyle(Theme.text)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button(action: close) {
                    Text("esc")
                        .font(Theme.mono(11, .medium))
                        .foregroundStyle(Theme.secondaryText)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Theme.paletteBorder))
                }
                .buttonStyle(.plain)
                .help("Cerrar")
                .accessibilityLabel("Cerrar")
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
            .overlay(alignment: .bottom) {
                Rectangle().fill(Theme.paletteDivider).frame(height: 1)
            }

            ScrollView {
                HStack(alignment: .top, spacing: 24) {
                    column(columns.left)
                    column(columns.right)
                }
                .padding(16)
            }
            .scrollIndicators(.never)
            .frame(maxHeight: 460)
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(width: 720)
        .background(Theme.paletteBackground, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.paletteBorder))
        .shadow(color: .black.opacity(0.4), radius: 24, y: 12)
    }

    private func column(_ groups: [ShortcutGroup]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(groups, id: \.title) { group in
                VStack(alignment: .leading, spacing: 0) {
                    Text(group.title)
                        .font(Theme.chrome(12))
                        .foregroundStyle(Theme.tertiaryText)
                        .padding(.horizontal, 8)
                        .padding(.bottom, 4)
                        .accessibilityAddTraits(.isHeader)
                    ForEach(group.items, id: \.title) { item in
                        ShortcutRow(item: item)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func close() {
        actions.window.shortcutsOpen = false
    }
}

private struct ShortcutRow: View {
    let item: ShortcutItem
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 8) {
            Text(item.title)
                .font(Theme.chrome(13))
                .foregroundStyle(Theme.text)
                .lineLimit(1)
            Spacer(minLength: 8)
            Text(item.keys)
                .font(Theme.mono(11))
                .foregroundStyle(Theme.secondaryText)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(hovering ? Theme.hoverFill : .clear, in: RoundedRectangle(cornerRadius: 6))
        .onHover { hovering = $0 }
        .accessibilityElement(children: .combine)
    }
}
