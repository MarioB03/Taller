import SwiftUI
import TallerCore

/// Capa sobre la zona de terminales mientras se arrastra una sesión de la barra lateral: dos
/// mitades a todo el alto donde soltarla para ponerla en pantalla dividida. La mitad bajo el
/// cursor se resalta con la sesión; la otra se queda tenue.
struct SplitDropOverlay: View {
    let session: SessionModel
    /// El mismo título que su fila de la barra (`AppModel.rowTitle(for:)`).
    let title: String
    let actions: AppActions

    /// Mitad bajo el cursor (`nil` si el cursor no está sobre la capa).
    @State private var targeted: PaneSide?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 0) {
            half(.left)
            Rectangle().fill(Theme.border).frame(width: 1)
            half(.right)
        }
        // Tapa un poco las terminales para que el texto se lea encima de ellas.
        .background(Theme.background.opacity(0.7))
        .accessibilityElement(children: .contain)
    }

    private func half(_ side: PaneSide) -> some View {
        let isTargeted = targeted == side
        return ZStack {
            Rectangle().fill(isTargeted ? Theme.accent.opacity(0.15) : Color.clear)
            VStack(spacing: 10) {
                SessionAvatarView(name: session.displayName, kind: session.kind, size: 34,
                                  colorIndex: actions.model.colorIndex(for: session.id))
                Text(title)
                    .font(Theme.chrome(14, .semibold))
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                Text(side == .left ? "Soltar a la izquierda" : "Soltar a la derecha")
                    .font(Theme.chrome(12))
                    .foregroundStyle(isTargeted ? Theme.accentText : Theme.secondaryText)
            }
            .padding(.horizontal, 16)
            // La mitad que no está bajo el cursor, tenue.
            .opacity(isTargeted ? 1 : 0.35)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .dropDestination(for: SessionRowDrag.self) { items, _ in
            targeted = nil
            guard let id = items.first?.id else { return false }
            return actions.dropForSplit(id, side: side)
        } isTargeted: { isOver in
            if isOver {
                targeted = side
            } else if targeted == side {
                targeted = nil
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.12), value: isTargeted)
    }
}
