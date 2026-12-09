import SwiftUI

/// Medidas compartidas por el triángulo de plegar y la línea guía de los grupos de la barra lateral.
enum SessionGroupChrome {
    /// Columna fija a la izquierda de toda fila de primer nivel: en las cabezas lleva el triángulo.
    static let columnWidth: CGFloat = 12
    /// Centro del avatar de la cabeza, medido desde el borde izquierdo de la fila (columna
    /// incluida): ahí va la línea guía de las hijas.
    static let guideX: CGFloat = columnWidth + 8 + 11
    /// Sangría de las hijas: su fondo de selección empieza a la derecha de la línea guía.
    static let childIndent: CGFloat = guideX + 5
}

/// Triángulo de plegar un grupo, siempre visible, en la columna izquierda de su cabeza. La zona de
/// clic es la columna entera a lo alto de la fila; va fuera del botón de la fila, así que no la
/// selecciona.
struct GroupDisclosure: View {
    let collapsed: Bool
    /// Se pasa el ratón por la fila: el triángulo se aclara.
    let highlighted: Bool
    let title: String
    let action: () -> Void

    var body: some View {
        Button { action() } label: {
            Image(systemName: collapsed ? "chevron.right" : "chevron.down")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(highlighted ? Theme.secondaryText : Theme.tertiaryText)
                // A la altura de la primera línea (el nombre).
                .padding(.top, 10)
                .frame(width: SessionGroupChrome.columnWidth)
                .frame(maxHeight: .infinity, alignment: .top)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(collapsed ? "Mostrar las sesiones anidadas" : "Ocultar las sesiones anidadas")
        .accessibilityLabel(title)
    }
}

/// Línea vertical que une las hijas de un grupo con el avatar de su madre.
struct GroupGuideLine: View {
    var body: some View {
        Rectangle()
            .fill(Theme.controlBorder)
            .frame(width: 1)
            .frame(maxHeight: .infinity)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
