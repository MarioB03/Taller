import AppKit
import SwiftUI
import TallerCore

/// Cabecera de un proyecto en la barra lateral (spec §4): triángulo, avatar, nombre, fijado,
/// nº de sesiones y, si sus filas no se ven, un punto con su peor estado. Un clic pliega o
/// despliega; el `+` (al pasar el ratón) abre una sesión nueva en el proyecto.
///
/// Arrastrar y soltar cabeceras lo pone `SidebarView`, que es quien pinta la línea de inserción.
struct ProjectHeader: View {
    let section: ProjectSection
    /// Las que esperan respuesta (`AppModel.SidebarSnapshot`): se ven arriba, no aquí.
    let waiting: Set<UUID>
    /// Carpeta principal del proyecto, calculada por la barra.
    let mainSessionID: UUID?
    /// Subir o bajar el proyecto un puesto sin arrastrar; `nil` si no puede.
    var moveUp: (() -> Void)?
    var moveDown: (() -> Void)?
    let actions: AppActions

    @State private var hovering = false
    @State private var confirmingClose = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var model: AppModel { actions.model }

    /// Alto de la cabecera.
    static let height: CGFloat = 26
    /// Lado del avatar del proyecto.
    static let avatarSize: CGFloat = 18
    /// Margen izquierdo del contenido, ancho del triángulo y hueco entre elementos.
    private static let leadingPadding: CGFloat = 6
    private static let chevronWidth: CGFloat = 10
    private static let spacing: CGFloat = 6
    /// Dónde empieza el avatar desde el borde de la cabecera: las filas de sesión ponen ahí su
    /// indicador de estado.
    static let avatarLeading = leadingPadding + chevronWidth + spacing
    /// Dónde empieza el nombre del proyecto: las filas de sesión alinean ahí su título.
    static let nameLeading = avatarLeading + avatarSize + spacing

    var body: some View {
        HStack(spacing: 0) {
            toggleButton
            newSessionMenu
                .opacity(hovering ? 1 : 0)
                .allowsHitTesting(hovering)
        }
        .padding(.trailing, 4)
        .frame(height: Self.height)
        .background(background, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        .onHover { hovering = $0 }
        .contextMenu { contextMenuItems }
        .alert("¿Cerrar todas las sesiones de \(section.name)?", isPresented: $confirmingClose) {
            Button("Cerrar todas", role: .destructive) { actions.closeProject(section.key) }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("Claude Code está trabajando en alguna de ellas. Si las cierras, se detendrá.")
        }
    }

    // MARK: Contenido

    private var toggleButton: some View {
        Button(action: toggle) {
            HStack(spacing: Self.spacing) {
                Image(systemName: section.collapsed ? "chevron.right" : "chevron.down")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(hovering ? Theme.secondaryText : Theme.tertiaryText)
                    .frame(width: Self.chevronWidth)
                SessionAvatarView(name: section.name, kind: .claude, size: Self.avatarSize,
                                  colorIndex: model.projectColor(section.key))
                Text(section.name)
                    .font(Theme.chrome(12, .semibold))
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                    .truncationMode(.tail)
                if section.pinned {
                    Image(systemName: "pin.fill")
                        .font(.system(size: 9))
                        .foregroundStyle(Theme.mutedText)
                        .help("Proyecto fijado")
                }
                if rowsHidden {
                    StatusDot(color: worstColor)
                        .help(worstLabel)
                }
                Spacer(minLength: 4)
                Text("\(section.sessions.count)")
                    .font(Theme.chrome(11))
                    .monospacedDigit()
                    .foregroundStyle(Theme.mutedText)
            }
            .padding(.leading, Self.leadingPadding)
            .padding(.trailing, 4)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(section.collapsed ? "Mostrar las sesiones de \(section.name)" : "Ocultar las sesiones de \(section.name)")
        .accessibilityLabel("\(section.collapsed ? "Desplegar" : "Plegar") \(section.name)")
        .accessibilityValue(accessibilityValue)
        .accessibilityAddTraits(hiddenSelection == .main ? [.isHeader, .isSelected] : .isHeader)
        .accessibilityActions {
            if let moveUp { Button("Subir", action: moveUp) }
            if let moveDown { Button("Bajar", action: moveDown) }
        }
    }

    /// `+`: sesión nueva en la carpeta principal del proyecto.
    private var newSessionMenu: some View {
        Menu {
            Button("Nueva sesión de Claude Code") { actions.newSession(inProject: section.key, kind: .claude) }
            Button("Nueva terminal") { actions.newSession(inProject: section.key, kind: .terminal) }
            if let main = mainSession, main.git != nil {
                Button("Nuevo worktree…") { actions.newWorktree(from: main.id) }
            }
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Theme.secondaryText)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .frame(width: 20, height: 20)
        .contentShape(Rectangle())
        .hoverHighlight(cornerRadius: 5)
        .help("Nueva sesión en \(section.name)")
        .accessibilityLabel("Nueva sesión en \(section.name)")
    }

    @ViewBuilder
    private var contextMenuItems: some View {
        Button(section.pinned ? "Dejar de fijar" : "Fijar proyecto") {
            model.setProjectPinned(!section.pinned, key: section.key)
        }
        ProjectColorMenu(model: model, key: section.key)
        Button(section.collapsed ? "Desplegar" : "Plegar", action: toggle)
        Button("Mover arriba") { moveUp?() }.disabled(moveUp == nil)
        Button("Mover abajo") { moveDown?() }.disabled(moveDown == nil)
        Divider()
        // Lo mismo que el `+`, que solo se ve con el ratón encima: así llega el teclado y VoiceOver.
        Button("Nueva sesión de Claude Code") { actions.newSession(inProject: section.key, kind: .claude) }
        Button("Nueva terminal") { actions.newSession(inProject: section.key, kind: .terminal) }
        if let main = mainSession, main.git != nil {
            Button("Nuevo worktree…") { actions.newWorktree(from: main.id) }
        }
        Divider()
        Button("Abrir en Finder") {
            if let mainSession { actions.openInFinder(mainSession) }
        }
        .disabled(mainSession?.folderMissing ?? true)
        Divider()
        Button("Cerrar todas las sesiones…") {
            if model.closeProjectNeedsConfirmation(section.key) {
                confirmingClose = true
            } else {
                actions.closeProject(section.key)
            }
        }
    }

    // MARK: Estado

    private func toggle() {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.15)) {
            model.toggleProject(section.key)
        }
    }

    private var mainSession: SessionModel? { mainSessionID.flatMap(model.session) }

    /// No se ve ninguna fila del proyecto: plegado o con todas sus sesiones esperando (spec §2).
    private var rowsHidden: Bool {
        section.collapsed || section.sessions.allSatisfy(waiting.contains)
    }

    /// Fondo de seleccionada si el proyecto está plegado y oculta la sesión del panel principal
    /// (o, más tenue, la del derecho). Si no, el de pasar el ratón.
    private var background: Color {
        switch hiddenSelection {
        case .main: Theme.sidebarSelectedRow
        case .secondary: Theme.secondarySelectedRow
        case nil: hovering ? Theme.hoverFill : .clear
        }
    }

    private enum HiddenSelection { case main, secondary }

    /// Plegado, esconde la sesión del panel principal o la del derecho.
    private var hiddenSelection: HiddenSelection? {
        guard section.collapsed else { return nil }
        let hidden = { (id: UUID?) in id.map { section.sessions.contains($0) && !waiting.contains($0) } ?? false }
        if hidden(model.selectedID) { return .main }
        if hidden(model.secondary?.id) { return .secondary }
        return nil
    }

    private var worstStatus: SessionStatus {
        switch section.worst {
        // Solo importa el color: las fechas y textos no se usan.
        case .waiting: .waiting(message: "")
        case .working: .working(since: .distantPast, activity: "")
        case .idle: .idle(since: .distantPast)
        case .inactive: .notStarted
        }
    }

    private var worstColor: Color { Theme.style(for: worstStatus).dot }

    private var worstLabel: String {
        switch section.worst {
        case .waiting: "Alguna sesión espera tu respuesta"
        case .working: "Alguna sesión está trabajando"
        case .idle: "Sesiones terminadas"
        case .inactive: "Sin Claude Code en marcha"
        }
    }

    private var accessibilityValue: String {
        let count = section.sessions.count
        var parts = [count == 1 ? "1 sesión" : "\(count) sesiones"]
        if section.pinned { parts.append("fijado") }
        if rowsHidden { parts.append(worstLabel) }
        switch hiddenSelection {
        case .main: parts.append("contiene la sesión abierta")
        case .secondary: parts.append("contiene la sesión del panel derecho")
        case nil: break
        }
        return parts.joined(separator: ", ")
    }
}
