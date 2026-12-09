import AppKit
import SwiftUI
import TallerCore

/// Fila de la barra lateral: icono, nombre, atajo, rama y estado con actividad.
struct SessionRow: View {
    let session: SessionModel
    /// Su sitio en Fijadas/Sesiones (hija, cabeza de grupo); `nil` en "Necesitan tu atención",
    /// donde no se anida.
    var layout: SidebarRow? = nil
    let shortcut: Int?
    let isSelected: Bool
    /// Está en el panel derecho de la pantalla dividida.
    var isSecondary = false
    /// Borde en el que se pinta la línea de inserción al arrastrar otra fila; `nil` sin línea.
    var insertion: InsertionMarker.Edge? = nil
    /// Es la fila arrastrada o una hija pintada de la madre arrastrada: se atenúa.
    var isDragged = false
    let actions: AppActions

    @State private var hovering = false

    /// Pie del avatar de la cabeza (margen 7 + ajuste 1 + avatar 22) más 3 pt de aire: desde ahí
    /// baja la línea guía de un grupo desplegado.
    private static let headAvatarBottom: CGFloat = 33
    /// Desplazamiento de la línea de inserción desde el borde de la fila: la mitad del punto (3 pt) más
    /// la mitad del hueco de 2 pt entre filas, para que quede en medio del hueco.
    private static let insertionOffset: CGFloat = 4

    private var model: AppModel { actions.model }
    private var isChild: Bool { layout?.isChild ?? false }
    private var avatarSize: CGFloat { isChild ? 18 : 22 }
    private var indent: CGFloat { isChild ? SessionGroupChrome.childIndent : 0 }
    /// Clave del grupo (id de su cabeza) si esta fila es su cabeza (real o provisional) y tiene hijas.
    private var headGroupKey: String? {
        guard let layout, !layout.isChild, layout.childCount > 0 else { return nil }
        return layout.groupKey
    }
    private var isCollapsed: Bool {
        headGroupKey.map(model.collapsedGroups.contains) ?? false
    }

    var body: some View {
        // La columna del triángulo va fuera del botón y del fondo de la fila: su clic no selecciona.
        HStack(spacing: 0) {
            if !isChild {
                disclosureColumn
            }
            rowBody
        }
        .overlay(alignment: .topLeading) {
            // En una cabeza desplegada, la línea guía baja desde su avatar hasta la primera hija.
            if headGroupKey != nil, !isCollapsed {
                GroupGuideLine()
                    .padding(.top, Self.headAvatarBottom)
                    .padding(.bottom, -1)
                    .offset(x: SessionGroupChrome.guideX)
            }
        }
        .onHover { hovering = $0 }
        .opacity(isDragged ? 0.4 : 1)
        .padding(.leading, indent)
        .overlay(alignment: .leading) {
            // En una hija, la línea cubre su alto y el hueco de 2 pt hasta las vecinas.
            if isChild {
                GroupGuideLine()
                    .padding(.vertical, -1)
                    .offset(x: SessionGroupChrome.guideX)
            }
        }
        // La fila con línea de inserción va por encima de las vecinas: la línea sobresale
        // hacia la siguiente y, si no, quedaría tapada por su fondo.
        .zIndex(insertion != nil ? 1 : 0)
        // En un overlay para no cambiar la altura de la fila; centrada en el hueco entre filas.
        .overlay(alignment: insertion == .bottom ? .bottom : .top) {
            if let insertion {
                insertionLine
                    .offset(y: insertion == .top ? -Self.insertionOffset : Self.insertionOffset)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .contextMenu {
            contextMenuItems
        }
    }

    /// Columna izquierda: el triángulo en la cabeza de un grupo; vacía en el resto, para que
    /// todas las filas de primer nivel queden alineadas.
    @ViewBuilder
    private var disclosureColumn: some View {
        if let key = headGroupKey {
            GroupDisclosure(collapsed: isCollapsed, highlighted: hovering, title: groupToggleTitle) {
                model.toggleGroup(key)
            }
        } else {
            Color.clear.frame(width: SessionGroupChrome.columnWidth)
        }
    }

    private var rowBody: some View {
        // Los botones del permiso van fuera del botón de la fila: dentro de otro botón no
        // siempre reciben el clic.
        VStack(alignment: .leading, spacing: 0) {
            Button { actions.select(session.id) } label: {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    content(activity: activityText(now: context.date))
                }
            }
            .buttonStyle(.plain)
            .help(helpText)
            // VoiceOver también pliega desde la fila, sin buscar el triángulo.
            .accessibilityActions {
                if let key = headGroupKey {
                    Button(groupToggleTitle) { model.toggleGroup(key) }
                }
            }
            if let permission = session.pendingPermission {
                permissionBar(permission)
            }
        }
        .background(rowBackground, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
    }

    @ViewBuilder
    private var contextMenuItems: some View {
        Button("Renombrar…") { actions.rename(session.id) }
        // Lo que es de Claude Code no tiene sentido en una terminal.
        if session.kind == .claude {
            Button("Argumentos de Claude Code…") { actions.editArguments(session.id) }
            Button("Retomar otra conversación…") { actions.resumeConversation(from: session.id) }
        }
        Button("Abrir terminal aquí") { actions.openTerminal(nextTo: session.id) }
            .disabled(session.folderMissing)
        if session.git != nil {
            Button("Nueva sesión en un worktree…") { actions.newWorktree(from: session.id) }
        }
        Divider()
        SessionStyleMenu(model: model, id: session.id)
        if let key = headGroupKey {
            Button(groupToggleTitle) { model.toggleGroup(key) }
        }
        Divider()
        Button("Cerrar sesión") { actions.requestClose(session.id) }
        if session.git?.isLinkedWorktree == true {
            Button("Cerrar y eliminar worktree…") { actions.requestRemoveWorktree(session.id) }
        }
    }

    /// Línea de inserción como la de Finder: punto de 6 pt al inicio y línea de 2 pt.
    private var insertionLine: some View {
        HStack(spacing: 0) {
            Circle().fill(Theme.accent).frame(width: 6, height: 6)
            Rectangle().fill(Theme.accent).frame(height: 2)
        }
        .frame(height: 6)
    }

    /// Plegar o desplegar el grupo: en el triángulo, el menú contextual y VoiceOver.
    private var groupToggleTitle: String {
        isCollapsed ? "Desplegar grupo" : "Plegar grupo"
    }

    /// Ayuda de la fila: el título completo y el último prompt (la fila los corta a una línea).
    private var helpText: String {
        var lines: [String] = []
        // Con nombre propio, la carpeta ya no se ve en la fila.
        let folder = (session.record.path as NSString).lastPathComponent
        if !session.displayName.hasPrefix(folder) {
            lines.append("Carpeta: \(folder)")
        }
        if let title = SessionText.topic(title: session.conversationTitle, lastPrompt: nil) {
            lines.append(title)
        }
        if let prompt = SessionText.topic(title: nil, lastPrompt: session.lastPrompt) {
            lines.append("Último prompt: \(prompt)")
        }
        return lines.joined(separator: "\n")
    }

    private func activityText(now: Date) -> String {
        session.folderMissing
            ? "La carpeta ya no existe"
            : SessionText.activity(session.status, now: now, waitingSince: session.waitingSince, kind: session.kind)
    }

    private func content(activity: String) -> some View {
        let style = Theme.style(for: session.status)
        return HStack(alignment: .top, spacing: 9) {
            SessionAvatarView(name: session.displayName, kind: session.kind, size: avatarSize,
                              colorIndex: model.colorIndex(for: session.id))
                .padding(.top, isChild ? 2 : 1)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text(session.displayName)
                        .font(Theme.chrome(13, isSelected ? .semibold : .medium))
                        .lineLimit(1)
                        .truncationMode(.tail)
                    if isCollapsed, let count = layout?.childCount {
                        Text("\(count) más")
                            .font(Theme.chrome(11, .medium))
                            .monospacedDigit()
                            .foregroundStyle(Theme.secondaryText)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(Theme.chipBackground, in: Capsule())
                            .fixedSize()
                            .help(count == 1 ? "1 sesión anidada más" : "\(count) sesiones anidadas más")
                    }
                    Spacer(minLength: 0)
                    if let gauge = session.contextGauge, gauge.level >= .warning {
                        Text("\(gauge.percent) %")
                            .font(Theme.mono(11, .semibold))
                            .foregroundStyle(Theme.context(gauge.level))
                            .help("Contexto al \(gauge.percent) %: \(gauge.level.advice)")
                    }
                    // El atajo solo se ve al pasar el ratón: así la lista no se llena de ⌘1…⌘9.
                    if let shortcut {
                        Text("⌘\(shortcut)")
                            .font(Theme.chrome(11))
                            .foregroundStyle(Theme.mutedText)
                            .opacity(hovering ? 1 : 0)
                    }
                }
                // En una hija el nombre suele repetir el del repo: la rama sube y el tema baja.
                if isChild {
                    branchLine(color: Theme.secondaryText)
                    topicLine
                } else {
                    topicLine
                    branchLine(color: Theme.tertiaryText)
                }
                HStack(spacing: 6) {
                    StatusDot(color: style.dot)
                    Text(activity)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                .font(Theme.chrome(12))
                .foregroundStyle(style.activity)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(RoundedRectangle(cornerRadius: 6))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText(activity: activity))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    @ViewBuilder
    private var topicLine: some View {
        if let topic = session.topic {
            Text(topic)
                .font(Theme.chrome(12))
                .foregroundStyle(Theme.secondaryText)
                .lineLimit(1)
                .truncationMode(.tail)
        }
    }

    @ViewBuilder
    private func branchLine(color: Color) -> some View {
        if let git = session.git {
            HStack(spacing: 6) {
                Text(git.branch)
                    .foregroundStyle(color)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if git.files > 0 {
                    Text("●")
                        .foregroundStyle(Theme.attentionTitle)
                        .help("\(git.files) \(git.files == 1 ? "fichero" : "ficheros") sin commitear")
                }
                let sync = SessionText.aheadBehind(ahead: git.ahead, behind: git.behind)
                if !sync.isEmpty {
                    Text(sync).foregroundStyle(Theme.tertiaryText).fixedSize()
                }
            }
            .font(Theme.mono(11))
        }
    }

    /// Lo que pide Claude Code y los botones para responder sin ir a la terminal. Alineado con
    /// el texto de la fila (detrás del avatar).
    private func permissionBar(_ permission: PendingPermission) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            if permission.activity != nil {
                Text(permission.summary)
                    .font(Theme.mono(11))
                    .foregroundStyle(Theme.secondaryText)
                    .lineLimit(2)
                    .truncationMode(.tail)
                    .help(permission.message)
            }
            HStack(spacing: 4) {
                permissionButton("Permitir", answer: .allow, permission: permission)
                    .foregroundStyle(Theme.accentText)
                permissionButton("Denegar", answer: .deny, permission: permission)
                    .foregroundStyle(Theme.secondaryText)
            }
        }
        .padding(.leading, 8 + avatarSize + 9)
        .padding(.trailing, 8)
        .padding(.bottom, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func permissionButton(_ title: String, answer: PermissionAnswer, permission: PendingPermission) -> some View {
        Button {
            actions.model.answerPermission(answer, requestID: permission.id, in: session.id)
        } label: {
            Text(title)
                .font(Theme.chrome(12, .medium))
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .hoverHighlight(cornerRadius: 5)
        }
        .buttonStyle(.plain)
        .help(answer == .allow
              ? "Pulsa ↵ en el diálogo de Claude Code: permitir esta vez"
              : "Pulsa Esc en el diálogo de Claude Code: no permitir")
    }

    /// Seleccionada: fondo plano. Panel derecho: el mismo a media opacidad. Encima: el de hover.
    private var rowBackground: Color {
        if isSelected { return Theme.selectedRow }
        if isSecondary { return Theme.selectedRow.opacity(0.5) }
        return hovering ? Theme.hoverFill : .clear
    }

    private func accessibilityText(activity: String) -> String {
        var parts = [session.displayName]
        if let topic = session.topic { parts.append(topic) }
        if let git = session.git {
            parts.append(git.isLinkedWorktree ? "worktree en la rama \(git.branch)" : "rama \(git.branch)")
            if git.files > 0 { parts.append("cambios sin commitear") }
            let sync = SessionText.aheadBehindSummary(ahead: git.ahead, behind: git.behind)
            if !sync.isEmpty { parts.append(sync) }
        }
        parts.append(activity)
        if let gauge = session.contextGauge, gauge.level >= .warning {
            parts.append("contexto al \(gauge.percent) por ciento")
        }
        if isCollapsed, let count = layout?.childCount {
            parts.append(count == 1 ? "1 sesión anidada más, plegada" : "\(count) sesiones anidadas más, plegadas")
        }
        if let shortcut { parts.append("Comando \(shortcut)") }
        if isSecondary { parts.append("panel derecho") }
        return parts.joined(separator: ", ")
    }
}

/// *Fijar arriba* / *Dejar de fijar* y el submenú *Color*: en el menú contextual de la fila y en
/// el menú Sesión.
struct SessionStyleMenu: View {
    let model: AppModel
    let id: UUID

    var body: some View {
        let pinned = model.isPinned(id)
        Button(pinned ? "Dejar de fijar" : "Fijar arriba") { model.setPinned(!pinned, for: id) }
        let current = model.colorIndex(for: id)
        Menu("Color") {
            Toggle("Automático", isOn: Binding(get: { current == nil }, set: { _ in model.setColor(nil, for: id) }))
            Divider()
            ForEach(Theme.avatarColorNames.indices, id: \.self) { index in
                Toggle(isOn: Binding(get: { current == index }, set: { _ in model.setColor(index, for: id) })) {
                    Label {
                        Text(Theme.avatarColorNames[index])
                    } icon: {
                        Image(nsImage: Self.swatch(index))
                    }
                }
            }
        }
    }

    /// Muestra del tono para el menú: un círculo del color de las iniciales del avatar. No es
    /// plantilla, así que el menú respeta su color; se dibuja con la apariencia del menú.
    private static func swatch(_ index: Int) -> NSImage {
        let color = NSColor(Theme.avatarPalette[index].foreground)
        let image = NSImage(size: NSSize(width: 12, height: 12), flipped: false) { rect in
            color.setFill()
            NSBezierPath(ovalIn: rect.insetBy(dx: 1, dy: 1)).fill()
            return true
        }
        image.isTemplate = false
        return image
    }
}
