import AppKit
import CoreTransferable
import SwiftUI
import TallerCore
import UniformTypeIdentifiers

/// Barra lateral: buscador ⌘K, grupo de atención, sesiones, árbol de proyectos, reproductor de música y pie con "Nueva sesión".
struct SidebarView: View {
    let model: AppModel
    let actions: AppActions
    let player: PlayerModel

    /// Fila sobre la que se está arrastrando otra sesión y la línea de inserción que le toca
    /// (`nil` si soltar ahí no movería nada).
    @State private var dropHover: DropHover?
    /// Proyecto sobre cuya cabecera se está arrastrando otra y el borde de su sección en el que
    /// va la línea (`nil` si soltar ahí no movería nada).
    @State private var projectDropHover: ProjectDropHover?
    /// Tarea que limpia el arrastre en curso (`window.draggingSession`/`draggingProject`) al
    /// soltar el botón; se cancela al empezar otro arrastre.
    @State private var dragReset: Task<Void, Never>?
    /// El resaltado de la sesión seleccionada se desliza por aquí de una fila a otra.
    @Namespace private var selection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct DropHover: Equatable {
        let target: UUID
        let marker: InsertionMarker?
    }

    private struct ProjectDropHover: Equatable {
        let target: String
        let edge: InsertionMarker.Edge?
    }

    /// Aire entre proyectos (spec §8).
    private static let projectSpacing: CGFloat = 10

    private var window: WindowState { actions.window }

    private var moveAnimation: Animation? { reduceMotion ? nil : Theme.Motion.list }

    /// Lo que cambia el orden o el número de filas: al cambiar, entran, salen y se recolocan animadas.
    private struct LayoutKey: Equatable {
        let attention: [UUID]
        let sections: [ProjectSection]
    }

    /// Fila que entra bajando un poco y sale con un fundido.
    private static let rowTransition = AnyTransition.asymmetric(
        insertion: .opacity.combined(with: .offset(y: -6)),
        removal: .opacity
    )

    var body: some View {
        VStack(spacing: 0) {
            // Hueco para los botones de la ventana.
            Color.clear.frame(height: Theme.trafficLightsHeight)

            searchButton
                .padding(.horizontal, 10)
                .padding(.top, 2)
                .padding(.bottom, 14)

            ScrollView {
                let snap = model.sidebarSnapshot
                // Mientras se resuelven las claves de proyecto del arranque no se pintan los
                // proyectos: así ninguna sesión cambia de sección ante el usuario (spec §1).
                let sections = model.projectKeysPending ? [] : snap.sections
                VStack(alignment: .leading, spacing: 16) {
                    if !snap.attention.isEmpty {
                        attentionGroup(snap.attention, snap: snap)
                            .transition(Self.rowTransition)
                    }
                    if !sections.isEmpty {
                        VStack(alignment: .leading, spacing: Self.projectSpacing) {
                            ForEach(Array(sections.enumerated()), id: \.element.key) { i, section in
                                projectSection(section, snap: snap,
                                               above: i > 0 && sections[i - 1].pinned == section.pinned ? sections[i - 1].key : nil,
                                               below: i + 1 < sections.count && sections[i + 1].pinned == section.pinned
                                                   ? sections[i + 1].key : nil)
                            }
                        }
                    }
                    // Debajo de las sesiones y dentro del mismo scroll: no les quita sitio.
                    ProjectsSection(model: model, actions: actions)
                }
                .padding(.horizontal, 8)
                .padding(.top, 4)
                .padding(.bottom, 12)
                .motion(Theme.Motion.list, value: LayoutKey(attention: snap.attention.map(\.id), sections: sections))
                .motion(Theme.Motion.list, value: model.selectedID)
                .motion(Theme.Motion.list, value: model.secondary?.id)
            }
            .scrollIndicators(.never)

            if !model.liveStatusAvailable {
                liveStatusWarning
            }
            if player.card != .hidden {
                PlayerCard(player: player)
            }
            footer
        }
        .background(VisualEffectBackground(material: .sidebar))
    }

    private var searchButton: some View {
        Button(action: actions.togglePalette) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11, weight: .medium))
                Text("Buscar")
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("⌘K")
                    .font(Theme.chrome(11))
                    .foregroundStyle(Theme.mutedText)
            }
            .font(Theme.chrome(13))
            .foregroundStyle(Theme.tertiaryText)
            .padding(.horizontal, 8)
            .frame(height: 28)
            .background(Theme.quietFill, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Ir a sesión ⌘K")
    }

    /// "Necesitan tu atención": arriba, con una barra naranja a la izquierda de sus filas
    /// (spec §6). No se reordena, pero sus filas se pueden llevar a la zona de terminales para
    /// dividir.
    private func attentionGroup(_ items: [SessionModel], snap: AppModel.SidebarSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                SidebarGroupLabel(title: "Necesitan tu atención")
                Text("\(items.count)")
                    .font(Theme.chrome(11, .semibold))
                    .monospacedDigit()
                    .contentTransition(.numericText(value: Double(items.count)))
                    .foregroundStyle(Theme.mutedText)
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 4)
            .help("Ir a la siguiente que espera respuesta ⌘⇧A")
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)

            VStack(alignment: .leading, spacing: 2) {
                ForEach(items) { session in
                    draggableRow(sessionRow(session, snap: snap, marker: nil,
                                            projectName: model.projectName(for: session.id), showsProject: true),
                                 session: session)
                    .transition(Self.rowTransition)
                }
            }
            .padding(.leading, 6)
            .overlay(alignment: .leading) {
                Capsule()
                    .fill(Theme.attentionTitle)
                    .frame(width: 2)
                    .accessibilityHidden(true)
            }
        }
    }

    /// Un proyecto: su cabecera y, desplegado, sus sesiones salvo las que esperan respuesta
    /// (se ven arriba y dejan su hueco: conservan su número).
    private func projectSection(_ section: ProjectSection, snap: AppModel.SidebarSnapshot,
                                above: String?, below: String?) -> some View {
        let items = section.collapsed ? [] : section.sessions
            .filter { !snap.waiting.contains($0) }
            .compactMap(model.session)
        let marker = dropHover?.marker
        let lineEdge = projectDropHover?.target == section.key ? projectDropHover?.edge : nil
        return VStack(alignment: .leading, spacing: 2) {
            projectHeader(section, snap: snap, above: above, below: below)
            ForEach(Array(items.enumerated()), id: \.element.id) { i, session in
                // Subir y bajar sin arrastrar (menú y VoiceOver): sobre la vecina visible.
                let up = i > 0 ? items[i - 1].id : nil
                let down = i + 1 < items.count ? items[i + 1].id : nil
                reorderableRow(sessionRow(session, snap: snap, marker: marker, projectName: section.name,
                                          moveUp: up.map { target in { move(session.id, onto: target) } },
                                          moveDown: down.map { target in { move(session.id, onto: target) } }),
                               session: session)
                .transition(Self.rowTransition)
            }
        }
        .opacity(window.draggingProject == section.key ? 0.4 : 1)
        // La sección con línea va por encima de las vecinas: la línea sobresale hacia el hueco.
        .zIndex(lineEdge != nil ? 1 : 0)
        // Arriba de la cabecera si el proyecto sube; debajo de su última fila visible (o de la
        // cabecera, si está plegado) si baja. Centrada en el hueco entre proyectos.
        .overlay(alignment: lineEdge == .bottom ? .bottom : .top) {
            if let lineEdge {
                let offset = Self.projectSpacing / 2 + InsertionLine.height / 2
                InsertionLine()
                    .offset(y: lineEdge == .top ? -offset : offset)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }

    private func sessionRow(_ session: SessionModel, snap: AppModel.SidebarSnapshot, marker: InsertionMarker?,
                            projectName: String, showsProject: Bool = false,
                            moveUp: (() -> Void)? = nil, moveDown: (() -> Void)? = nil) -> SessionRow {
        SessionRow(
            session: session,
            rowTitle: snap.titles[session.id] ?? session.displayName,
            projectName: projectName,
            shortcut: snap.shortcuts[session.id],
            isSelected: session.id == model.selectedID,
            isSecondary: session.id == model.secondary?.id,
            showsProject: showsProject,
            insertion: marker?.anchor == session.id ? marker?.edge : nil,
            isDragged: window.draggingSession == session.id,
            moveUp: moveUp,
            moveDown: moveDown,
            selectionNamespace: selection,
            actions: actions
        )
    }

    private func move(_ id: UUID, onto target: UUID) {
        withAnimation(moveAnimation) { _ = model.move(id, onto: target) }
    }

    /// Cabecera que se arrastra sobre otra para reordenar proyectos. El modelo decide si se
    /// puede (solo dentro del mismo bloque, fijados o resto); `projectMarker` solo se usa para
    /// saber si hay línea y hacia dónde, porque su ancla puede ser una fila oculta.
    private func projectHeader(_ section: ProjectSection, snap: AppModel.SidebarSnapshot,
                               above: String?, below: String?) -> some View {
        ProjectHeader(
            section: section,
            waiting: snap.waiting,
            mainSessionID: snap.mainSessions[section.key],
            moveUp: above.map { target in { withAnimation(moveAnimation) { _ = model.moveProject(section.key, onto: target) } } },
            moveDown: below.map { target in { withAnimation(moveAnimation) { _ = model.moveProject(section.key, onto: target) } } },
            actions: actions
        )
            .draggable(beginProjectDrag(section)) {
                Text(section.name)
                    .font(Theme.chrome(12, .semibold))
                    .foregroundStyle(Theme.text)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Theme.sidebarSelectedRow, in: RoundedRectangle(cornerRadius: 8))
            }
            .dropDestination(for: ProjectHeaderDrag.self) { items, _ in
                projectDropHover = nil
                window.draggingProject = nil
                guard let key = items.first?.key, key != section.key else { return false }
                return withAnimation(moveAnimation) {
                    model.moveProject(key, onto: section.key)
                }
            } isTargeted: { targeted in
                if targeted {
                    let edge = window.draggingProject
                        .flatMap { model.projectMarker(moving: $0, onto: section.key)?.edge }
                    projectDropHover = ProjectDropHover(target: section.key, edge: edge)
                } else if projectDropHover?.target == section.key {
                    projectDropHover = nil
                }
            }
    }

    /// Arrastrar una fila sobre otra de su proyecto la coloca en su sitio (el modelo decide
    /// si se puede; entre proyectos no hace nada). Se arrastra un tipo propio
    /// de la app (`SessionRowDrag`), no texto: la terminal y otras apps lo ignoran.
    private func reorderableRow(_ row: SessionRow, session: SessionModel) -> some View {
        draggableRow(row, session: session)
            .dropDestination(for: SessionRowDrag.self) { items, _ in
                dropHover = nil
                window.draggingSession = nil
                // Una que espera respuesta (arrastrada desde "Necesitan tu atención") no se reordena.
                guard let id = items.first?.id, id != session.id, !isWaiting(id) else { return false }
                return withAnimation(moveAnimation) {
                    model.move(id, onto: session.id)
                }
            } isTargeted: { targeted in
                if targeted {
                    // Sin arrastre conocido (otra ventana) o sobre sí misma no hay línea.
                    let marker = window.draggingSession
                        .flatMap { isWaiting($0) ? nil : model.insertionMarker(moving: $0, onto: session.id) }
                    dropHover = DropHover(target: session.id, marker: marker)
                } else if dropHover?.target == session.id {
                    dropHover = nil
                }
            }
    }

    /// La sesión está en "Necesitan tu atención".
    private func isWaiting(_ id: UUID) -> Bool {
        model.attention.contains { $0.id == id }
    }

    /// Fila que se puede arrastrar: a otra fila para reordenar o a la zona de terminales para dividir.
    private func draggableRow(_ row: SessionRow, session: SessionModel) -> some View {
        row
            .draggable(beginDrag(session)) {
                // El mismo título que la fila (con " · 2" si se repite), no el nombre interno.
                Text(row.rowTitle)
                    .font(Theme.chrome(13, .medium))
                    .foregroundStyle(Theme.text)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Theme.sidebarSelectedRow, in: RoundedRectangle(cornerRadius: 8))
            }
    }

    /// Se evalúa al empezar el arrastre: anota qué fila se arrastra.
    private func beginDrag(_ session: SessionModel) -> SessionRowDrag {
        window.draggingProject = nil
        window.draggingSession = session.id
        resetDragOnMouseUp()
        return SessionRowDrag(id: session.id)
    }

    /// Se evalúa al empezar el arrastre: anota qué cabecera se arrastra.
    private func beginProjectDrag(_ section: ProjectSection) -> ProjectHeaderDrag {
        window.draggingSession = nil
        window.draggingProject = section.key
        resetDragOnMouseUp()
        return ProjectHeaderDrag(key: section.key)
    }

    /// Un arrastre cancelado no avisa: al soltar el botón se limpia, haya drop o no.
    private func resetDragOnMouseUp() {
        dragReset?.cancel()
        dragReset = Task { @MainActor in
            while NSEvent.pressedMouseButtons != 0 {
                try? await Task.sleep(for: .milliseconds(50))
                if Task.isCancelled { return }
            }
            window.draggingSession = nil
            window.draggingProject = nil
            dropHover = nil
            projectDropHover = nil
        }
    }

    /// El canal local de hooks no se pudo abrir (o se cerró): las terminales funcionan, pero
    /// los estados no se actualizan solos.
    private var liveStatusWarning: some View {
        let message = "Sin estado en vivo: no se pudo abrir el canal local."
        let reason = model.liveStatusIssue.map { "Motivo: \($0)" } ?? "Motivo desconocido."
        return HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 12, weight: .medium))
                .accessibilityHidden(true)
            Text(message)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(Theme.chrome(12))
        .foregroundStyle(Theme.attentionTitle)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .overlay(alignment: .top) {
            Rectangle().fill(Theme.border).frame(height: 1)
        }
        .help("\(message) Las terminales funcionan, pero el estado de las sesiones no se actualiza. \(reason)")
        .accessibilityElement(children: .combine)
        .accessibilityHint(reason)
    }

    /// "Hoy 3,4 M": tokens nuevos de Claude Code hoy. La ayuda da el desglose y los proyectos;
    /// un clic abre la ventana de Estadísticas.
    private func dailyUsageLabel(_ usage: DailyUsage) -> some View {
        let total = usage.total
        var lines = [
            "Claude Code hoy (también fuera de Taller): \(SessionText.tokens(usage.fresh)) tokens nuevos",
            "Entrada \(SessionText.tokens(total.input)) · salida \(SessionText.tokens(total.output)) · caché escrita \(SessionText.tokens(total.cacheCreation))",
            "Caché leída (no se suma): \(SessionText.tokens(total.cacheRead))",
        ]
        let top = usage.topProjects(5)
        if !top.isEmpty {
            lines.append("")
            lines += top.map { "\($0.name): \(SessionText.tokens($0.usage.input + $0.usage.output + $0.usage.cacheCreation))" }
        }
        lines += ["", "Clic para ver las estadísticas (⌘⇧U)"]
        return Button(action: actions.toggleStats) {
            Text("Hoy \(SessionText.tokens(usage.fresh))")
                .font(Theme.chrome(11))
                .monospacedDigit()
                .foregroundStyle(Theme.mutedText)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 4)
                .frame(height: 22)
                .contentShape(Rectangle())
                .hoverHighlight()
        }
        .buttonStyle(.plain)
        .help(lines.joined(separator: "\n"))
        .accessibilityLabel(lines.dropLast().joined(separator: ". "))
        .accessibilityHint("Abre las estadísticas")
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Button { actions.newSession() } label: {
                HStack(spacing: 7) {
                    Image(systemName: "plus")
                        .font(.system(size: 12, weight: .medium))
                    Text("Nueva sesión")
                        .font(Theme.chrome(13))
                }
                .foregroundStyle(Theme.secondaryText)
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(height: 28)
                .contentShape(Rectangle())
                .hoverHighlight()
            }
            .buttonStyle(.plain)
            .help("Nueva sesión ⌘N")
            .accessibilityLabel("Nueva sesión")

            if let usage = model.dailyUsage.usage, usage.fresh > 0 {
                dailyUsageLabel(usage)
            }

            SettingsLink {
                Image(systemName: "gearshape")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.tertiaryText)
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
                    .hoverHighlight()
            }
            .buttonStyle(.plain)
            .help("Ajustes")
            .accessibilityLabel("Ajustes")
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 8)
        .overlay(alignment: .top) {
            Rectangle().fill(Theme.border).frame(height: 1)
        }
    }
}

extension UTType {
    /// Tipo privado de la app para arrastrar filas de la barra lateral (declarado en Info.plist).
    static let tallerSessionRow = UTType(exportedAs: "local.taller.session-row")
}

/// Contenido de un arrastre de fila: solo el id de la sesión, en un tipo que nadie más acepta.
struct SessionRowDrag: Codable, Transferable {
    let id: UUID

    static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: .tallerSessionRow)
    }
}

extension UTType {
    /// Tipo privado de la app para arrastrar cabeceras de proyecto (declarado en Info.plist).
    static let tallerProjectHeader = UTType(exportedAs: "local.taller.project-header")
}

/// Contenido de un arrastre de cabecera: solo la clave del proyecto, en un tipo que nadie más
/// acepta (ni las filas de sesión ni la zona de terminales).
struct ProjectHeaderDrag: Codable, Transferable {
    let key: String

    static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: .tallerProjectHeader)
    }
}

/// Etiqueta de un grupo de la barra lateral ("Necesitan tu atención", "Abrir proyecto"):
/// 11 pt semibold en mayúsculas con algo de tracking (spec §8).
struct SidebarGroupLabel: View {
    let title: String
    var color: Color = Theme.tertiaryText

    var body: some View {
        Text(title)
            .font(Theme.chrome(11, .semibold))
            .textCase(.uppercase)
            .tracking(0.6)
            .foregroundStyle(color)
    }
}

/// Línea de inserción al arrastrar, como la de Finder: punto de 6 pt al inicio y línea de 2 pt.
struct InsertionLine: View {
    static let height: CGFloat = 6

    var body: some View {
        HStack(spacing: 0) {
            Circle().fill(Theme.accent).frame(width: Self.height, height: Self.height)
            Rectangle().fill(Theme.accent).frame(height: 2)
        }
        .frame(height: Self.height)
    }
}

/// Atajo de teclado dentro de un recuadro, como "⌘K".
struct ShortcutBadge: View {
    let text: String

    var body: some View {
        Text(text)
            .font(Theme.mono(11, .medium))
            .foregroundStyle(Theme.secondaryText)
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Theme.controlBorder))
    }
}
