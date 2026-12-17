import AppKit
import SwiftUI
import TallerCore

/// Fila de sesión de la barra lateral (spec §5): indicador de estado, título y, debajo, qué hace o
/// qué pide, con el contexto en número y en una barra fina al pie. Sin avatar: va sangrada bajo
/// la cabecera de su proyecto, con el título alineado con el nombre del proyecto.
struct SessionRow: View {
    let session: SessionModel
    /// Título de la fila (`AppModel.rowTitles`), calculado una vez por la barra.
    let rowTitle: String
    /// Nombre del proyecto, que la barra ya tiene: buscarlo aquí recorre el registro por fila.
    let projectName: String
    let shortcut: Int?
    let isSelected: Bool
    /// Está en el panel derecho de la pantalla dividida.
    var isSecondary = false
    /// Antepone "Proyecto · " al título: fuera de su sección ("Necesitan tu atención") hace falta
    /// saber de qué proyecto es.
    var showsProject = false
    /// Borde en el que se pinta la línea de inserción al arrastrar otra fila; `nil` sin línea.
    var insertion: InsertionMarker.Edge? = nil
    /// Es la fila arrastrada: se atenúa.
    var isDragged = false
    /// Subir o bajar la fila un puesto en su proyecto sin arrastrar; `nil` si no puede.
    var moveUp: (() -> Void)? = nil
    var moveDown: (() -> Void)? = nil
    /// Espacio de la barra lateral donde el resaltado de la selección se desliza de una fila a otra.
    var selectionNamespace: Namespace.ID? = nil
    let actions: AppActions

    @State private var hovering = false
    @Environment(\.windowIsOnScreen) private var windowIsOnScreen

    /// Desplazamiento de la línea de inserción desde el borde de la fila: la mitad del punto (3 pt) más
    /// la mitad del hueco de 2 pt entre filas, para que quede en medio del hueco.
    private static let insertionOffset: CGFloat = 4
    /// Lado del indicador de estado.
    private static let indicatorSize: CGFloat = 12
    /// Margen derecho del contenido.
    private static let trailingPadding: CGFloat = 8
    /// Lado del icono de Claude delante del título: el de las mayúsculas de 13 pt.
    private static let claudeIconSize: CGFloat = 12

    private var model: AppModel { actions.model }

    var body: some View {
        rowBody
        .onHover { hovering = $0 }
        .opacity(isDragged ? 0.4 : 1)
        // La fila con línea de inserción va por encima de las vecinas: la línea sobresale
        // hacia la siguiente y, si no, quedaría tapada por su fondo.
        .zIndex(insertion != nil ? 1 : 0)
        // En un overlay para no cambiar la altura de la fila; centrada en el hueco entre filas.
        .overlay(alignment: insertion == .bottom ? .bottom : .top) {
            if let insertion {
                InsertionLine()
                    .offset(y: insertion == .top ? -Self.insertionOffset : Self.insertionOffset)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .contextMenu {
            contextMenuItems
        }
        .accessibilityActions {
            if let moveUp { Button("Subir", action: moveUp) }
            if let moveDown { Button("Bajar", action: moveDown) }
        }
    }

    private var rowBody: some View {
        // Los botones del permiso van fuera del botón de la fila: dentro de otro botón no
        // siempre reciben el clic.
        VStack(alignment: .leading, spacing: 0) {
            Button { actions.select(session.id) } label: {
                if let tick = detailTick {
                    TimelineView(.periodic(from: tick.from, by: tick.every)) { context in
                        content(detail: detailText(now: context.date))
                    }
                } else {
                    content(detail: detailText(now: Date()))
                }
            }
            .buttonStyle(.plain)
            .help(helpText)
            if let permission = session.pendingPermission {
                permissionBar(permission)
            }
        }
        .background { selectionBackground }
        .motion(Theme.Motion.hover, value: hovering)
    }

    /// Fondo de la fila. El de la selección (y el del panel derecho) es una sola pieza que se
    /// desliza de la fila que lo deja a la que lo coge (`matchedGeometryEffect`).
    @ViewBuilder
    private var selectionBackground: some View {
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        if isSelected || isSecondary {
            let fill = shape.fill(isSelected ? selectedTint : selectedTint.opacity(0.45))
            if let selectionNamespace {
                fill.matchedGeometryEffect(id: isSelected ? "selected" : "secondary", in: selectionNamespace)
            } else {
                fill
            }
        } else {
            shape.fill(hovering ? Theme.hoverFill : .clear)
        }
    }

    /// Selección teñida con el color del proyecto (el de su avatar), en vez del azul de siempre.
    private var selectedTint: Color {
        Theme.avatar(for: projectName, colorIndex: model.colorIndex(for: session.id)).foreground.opacity(0.17)
    }

    @ViewBuilder
    private var contextMenuItems: some View {
        // Choques: ir a la otra sesión (separar el trabajo en un worktree ya está más abajo).
        let others = clashes.map(\.other).reduce(into: [UUID]()) { if !$0.contains($1) { $0.append($1) } }
        if !others.isEmpty {
            ForEach(others, id: \.self) { other in
                if model.session(other) != nil {
                    Button("Ir a \(model.rowTitle(for: other))") { actions.select(other) }
                }
            }
            Divider()
        }
        Button("Renombrar…") { actions.rename(session.id) }
        if moveUp != nil || moveDown != nil {
            Button("Mover arriba") { moveUp?() }.disabled(moveUp == nil)
            Button("Mover abajo") { moveDown?() }.disabled(moveDown == nil)
        }
        // Lo que es de Claude Code no tiene sentido en una terminal.
        if session.recordKind == .claude {
            Button("Argumentos de Claude Code…") { actions.editArguments(session.id) }
            Button("Retomar otra conversación…") { actions.resumeConversation(from: session.id) }
        }
        Button("Abrir terminal aquí") { actions.openTerminal(nextTo: session.id) }
            .disabled(session.folderMissing)
        if session.git != nil {
            Button("Nueva sesión en un worktree…") { actions.newWorktree(from: session.id) }
        }
        Divider()
        // El color y plegar son del proyecto: están en su cabecera.
        let key = model.projectKey(for: session.id)
        let pinned = model.isProjectPinned(key)
        Button(pinned ? "Dejar de fijar" : "Fijar proyecto") { model.setProjectPinned(!pinned, key: key) }
        Divider()
        Button("Cerrar sesión") { actions.requestClose(session.id) }
        if session.git?.isLinkedWorktree == true {
            Button("Cerrar y eliminar worktree…") { actions.requestRemoveWorktree(session.id) }
        }
    }

    // MARK: Textos

    /// Cada cuánto cambia la segunda línea: cada segundo trabajando (el tiempo que lleva), cada
    /// minuto esperando o terminada ("hace N min", alineado con el minuto en que empezó) y nunca
    /// en el resto ni con la ventana oculta. Así no se repintan todas las filas cada segundo.
    private var detailTick: (from: Date, every: TimeInterval)? {
        guard windowIsOnScreen, !session.folderMissing, session.kind == .claude else { return nil }
        switch session.status {
        case .working: return (.now, 1)
        case .waiting: return session.waitingSince.map { ($0, 60) }
        case .idle(let since): return (since, 60)
        case .notStarted, .claudeExited: return nil
        }
    }

    private var folder: String { (session.record.path as NSString).lastPathComponent }

    /// Línea 1: nombre propio, rama o carpeta; con el proyecto delante si hace falta.
    private var title: String {
        let title = rowTitle
        return showsProject ? "\(projectName) · \(title)" : title
    }

    /// Línea 2: qué hace, qué pide o el tema y cuándo terminó; la carpeta si es una terminal.
    private func detailText(now: Date) -> String {
        if session.folderMissing { return "La carpeta ya no existe" }
        return SessionText.rowDetail(session.status, kind: session.kind, topic: session.topic, folder: folder,
                                     waitingSince: session.waitingSince, now: now)
    }

    /// Ayuda de la fila: la carpeta si el título no la dice, y el tema y el último prompt
    /// completos (la fila los corta a una línea).
    private var helpText: String {
        var lines: [String] = []
        if rowTitle != folder {
            lines.append("Carpeta: \(folder)")
        }
        if let title = SessionText.topic(title: session.conversationTitle, lastPrompt: nil) {
            lines.append(title)
        }
        if let prompt = SessionText.topic(title: nil, lastPrompt: session.lastPrompt) {
            lines.append("Último prompt: \(prompt)")
        }
        if !clashes.isEmpty { lines.append(clashText) }
        return lines.joined(separator: "\n")
    }

    // MARK: Contenido

    private func content(detail: String) -> some View {
        let isWaiting = if case .waiting = session.status { true } else { false }
        return HStack(alignment: .top, spacing: 0) {
            // El indicador ocupa la columna del avatar de la cabecera, centrado en ella; el texto
            // empieza donde el nombre del proyecto.
            StatusIndicator(status: session.status, kind: session.kind, size: Self.indicatorSize)
                .frame(width: ProjectHeader.avatarSize, height: 16)
                .padding(.leading, ProjectHeader.avatarLeading)
                .padding(.trailing, ProjectHeader.nameLeading - ProjectHeader.avatarLeading - ProjectHeader.avatarSize)
            VStack(alignment: .leading, spacing: 2) {
                titleLine
                HStack(spacing: 6) {
                    Text(detail)
                        .font(Theme.chrome(12))
                        .foregroundStyle(isWaiting ? Theme.attentionTitle : Theme.secondaryText)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Spacer(minLength: 0)
                    if let gauge = session.contextGauge {
                        Text("\(gauge.percent) %")
                            .font(Theme.mono(11))
                            .foregroundStyle(Theme.context(gauge.level))
                            .contentTransition(.numericText(value: Double(gauge.percent)))
                            .fixedSize()
                            .help("Contexto al \(gauge.percent) %: \(gauge.level.advice)")
                    }
                }
                if let gauge = session.contextGauge {
                    ContextBar(gauge: gauge)
                        .padding(.top, 3)
                        .transition(.opacity)
                }
            }
            .motion(Theme.Motion.grow, value: session.contextGauge?.percent)
        }
        .padding(.trailing, Self.trailingPadding)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(RoundedRectangle(cornerRadius: 6))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText(detail: detail))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    private var titleLine: some View {
        HStack(spacing: 6) {
            // Con Claude Code abierto, también el lanzado a mano en una terminal: su icono delante
            // del título. Acompaña al indicador de estado, que sigue diciendo qué hace.
            if showsClaudeIcon {
                Image("ClaudeIcon")
                    .resizable()
                    .interpolation(.high)
                    .frame(width: Self.claudeIconSize, height: Self.claudeIconSize)
                    .help("Claude Code abierto")
                    .accessibilityHidden(true)
                    .transition(.scale(scale: 0.4).combined(with: .opacity))
            }
            Text(title)
                .font(Theme.chrome(13, isSelected ? .semibold : .regular))
                .foregroundStyle(isSelected ? Theme.text : Theme.branchText)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 0)
            clashMark
            gitMarks
            // El atajo solo se ve al pasar el ratón: así la lista no se llena de ⌘1…⌘9.
            if let shortcut {
                Text("⌘\(shortcut)")
                    .font(Theme.chrome(11))
                    .foregroundStyle(Theme.mutedText)
                    .fixedSize()
                    .opacity(hovering ? 1 : 0)
            }
        }
        .motion(Theme.Motion.pop, value: showsClaudeIcon)
    }

    private var showsClaudeIcon: Bool {
        !session.folderMissing && HostedClaude.showsClaudeIcon(kind: session.kind, status: session.status)
    }

    /// Otras sesiones han editado ficheros que esta también tiene (`FileClaims`).
    private var clashes: [FileClash] { model.fileClaims.clashes(for: session.id) }

    private var clashText: String {
        SessionText.clashHelp(clashes) { model.session($0) == nil ? "otra sesión" : model.rowTitle(for: $0) }
    }

    /// Triángulo naranja si hay choques; las acciones están en el menú contextual de la fila.
    @ViewBuilder
    private var clashMark: some View {
        if !clashes.isEmpty {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(Theme.mono(11))
                .foregroundStyle(Theme.attentionTitle)
                .help(clashText)
                .accessibilityLabel(clashText)
        }
    }

    /// ● si hay cambios sin commitear y ↑↓ respecto a la rama remota.
    @ViewBuilder
    private var gitMarks: some View {
        if let git = session.git {
            if git.files > 0 {
                Text("●")
                    .font(Theme.mono(11))
                    .foregroundStyle(Theme.attentionTitle)
                    .help("\(git.files) \(git.files == 1 ? "fichero" : "ficheros") sin commitear")
            }
            let sync = SessionText.aheadBehind(ahead: git.ahead, behind: git.behind)
            if !sync.isEmpty {
                Text(sync)
                    .font(Theme.mono(11))
                    .foregroundStyle(Theme.tertiaryText)
                    .fixedSize()
            }
        }
    }

    /// Lo que pide Claude Code y los botones para responder sin ir a la terminal. Alineado con
    /// el texto de la fila.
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
        .padding(.leading, ProjectHeader.nameLeading)
        .padding(.trailing, Self.trailingPadding)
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
        .accessibilityLabel("\(title) en \(rowTitle)")
        .help(answer == .allow
              ? "Pulsa ↵ en el diálogo de Claude Code: permitir esta vez"
              : "Pulsa Esc en el diálogo de Claude Code: no permitir")
    }

    /// Seleccionada: el acento. Panel derecho: el mismo, más tenue. Si no, el de pasar el ratón.
    private func accessibilityText(detail: String) -> String {
        var parts = [rowTitle, "proyecto \(projectName)"]
        if let git = session.git {
            parts.append(git.isLinkedWorktree ? "worktree en la rama \(git.branch)" : "rama \(git.branch)")
            if git.files > 0 { parts.append("cambios sin commitear") }
            let sync = SessionText.aheadBehindSummary(ahead: git.ahead, behind: git.behind)
            if !sync.isEmpty { parts.append(sync) }
        }
        parts.append(detail)
        if let gauge = session.contextGauge {
            parts.append("contexto al \(gauge.percent) por ciento")
        }
        if let shortcut { parts.append("Comando \(shortcut)") }
        if isSecondary { parts.append("panel derecho") }
        return parts.joined(separator: ", ")
    }
}

/// Indicador de estado de la fila (spec §5): anillo que gira (trabajando), punto naranja
/// (espera), ✓ (terminado), círculo vacío (sin arrancar o Claude cerrado) o el icono de
/// terminal (las terminales no tienen estado de Claude).
private struct StatusIndicator: View {
    let status: SessionStatus
    let kind: SessionKind
    let size: CGFloat

    /// Veces que la sesión ha terminado con la fila a la vista: cada una hace botar el ✓. No
    /// bota al abrir la app, solo al pasar a terminada.
    @State private var finished = 0

    /// Qué se dibuja, sin los datos que lleva cada estado: el cambio de uno a otro es lo que se anima.
    private enum Phase: Equatable { case terminal, working, waiting, idle, off }

    private var phase: Phase {
        if kind == .terminal { return .terminal }
        switch status {
        case .working: return .working
        case .waiting: return .waiting
        case .idle: return .idle
        case .notStarted, .claudeExited: return .off
        }
    }

    /// Un estado cede el sitio al siguiente encogiéndose mientras este crece.
    private static let swap = AnyTransition.scale(scale: 0.4).combined(with: .opacity)

    var body: some View {
        ZStack {
            switch phase {
            case .terminal:
                Image(systemName: "terminal")
                    .font(.system(size: size - 1))
                    .foregroundStyle(Theme.mutedText)
            case .working:
                WorkingRing(size: size)
                    .transition(Self.swap)
            case .waiting:
                WaitingDot(size: size * 0.6)
                    .transition(Self.swap)
            case .idle:
                Image(systemName: "checkmark")
                    .font(.system(size: size - 2, weight: .semibold))
                    .foregroundStyle(Theme.added.opacity(0.7))
                    .symbolEffect(.bounce, value: finished)
                    .transition(Self.swap)
            case .off:
                Circle()
                    .strokeBorder(Theme.mutedText, lineWidth: 1.2)
                    .frame(width: size - 2, height: size - 2)
                    .transition(Self.swap)
            }
        }
        .frame(width: size, height: size)
        .motion(Theme.Motion.pop, value: phase)
        .onChange(of: phase) { _, new in
            if new == .idle { finished += 1 }
        }
        .accessibilityHidden(true)
    }
}

/// Punto naranja de "espera": respira (crece y se aclara despacio) para llamar la atención sin
/// distraer. Como el anillo de trabajando, a pocos fotogramas y quieto con *Reducir movimiento*
/// o con la ventana oculta.
private struct WaitingDot: View {
    let size: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.windowIsOnScreen) private var windowIsOnScreen

    /// Segundos que dura una respiración.
    private static let period: Double = 1.8

    var body: some View {
        if reduceMotion || !windowIsOnScreen {
            dot(phase: 0)
        } else {
            TimelineView(.animation(minimumInterval: 1.0 / 20)) { context in
                let t = context.date.timeIntervalSinceReferenceDate / Self.period
                dot(phase: (1 - cos(t * 2 * .pi)) / 2)
            }
        }
    }

    /// `phase` de 0 (reposo) a 1 (lleno): el halo se abre y se desvanece alrededor del punto.
    private func dot(phase: Double) -> some View {
        Circle()
            .fill(Theme.attentionTitle)
            .frame(width: size, height: size)
            .background {
                Circle()
                    .fill(Theme.attentionTitle.opacity(0.35 * (1 - phase)))
                    .frame(width: size, height: size)
                    .scaleEffect(1 + phase * 0.9)
            }
    }
}

/// Anillo de "trabajando": da una vuelta por segundo (a ~10 fotogramas por segundo, que basta y cuesta poco); quieto con *Reducir movimiento*. El
/// ángulo sale de la hora, así que no depende de animaciones que la barra pueda interrumpir.
private struct WorkingRing: View {
    let size: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.windowIsOnScreen) private var windowIsOnScreen

    var body: some View {
        // Con la ventana minimizada o tapada no gira: 10 pintados por segundo que nadie ve.
        if reduceMotion || !windowIsOnScreen {
            ring(angle: .zero)
        } else {
            TimelineView(.animation(minimumInterval: 1.0 / 10)) { context in
                let seconds = context.date.timeIntervalSinceReferenceDate
                ring(angle: .degrees(seconds.truncatingRemainder(dividingBy: 1) * 360))
            }
        }
    }

    private func ring(angle: Angle) -> some View {
        Circle()
            .trim(from: 0, to: 0.7)
            .stroke(Theme.accent, style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
            .frame(width: size - 2, height: size - 2)
            .rotationEffect(angle)
    }
}

/// Barra de contexto de 2 pt al pie de la fila: ancho proporcional al % y color por nivel.
private struct ContextBar: View {
    let gauge: ContextGauge

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.quietFill)
                Capsule()
                    .fill(Theme.context(gauge.level))
                    .frame(width: proxy.size.width * CGFloat(gauge.percent) / 100)
            }
        }
        .frame(height: 2)
        .accessibilityHidden(true)
    }
}

/// *Fijar proyecto* / *Dejar de fijar* y el submenú *Color*, sobre el proyecto de la sesión
/// seleccionada: en el menú Sesión.
struct SessionStyleMenu: View {
    let model: AppModel
    let id: UUID

    var body: some View {
        let key = model.projectKey(for: id)
        let pinned = model.isProjectPinned(key)
        Button(pinned ? "Dejar de fijar" : "Fijar proyecto") { model.setProjectPinned(!pinned, key: key) }
        ProjectColorMenu(model: model, key: key)
    }
}

/// Submenú *Color* del avatar de un proyecto: automático o un tono de la paleta.
struct ProjectColorMenu: View {
    let model: AppModel
    let key: String

    var body: some View {
        let current = model.projectColor(key)
        Menu("Color") {
            Toggle("Automático", isOn: Binding(get: { current == nil }, set: { _ in model.setProjectColor(nil, key: key) }))
            Divider()
            ForEach(Theme.avatarColorNames.indices, id: \.self) { index in
                Toggle(isOn: Binding(get: { current == index }, set: { _ in model.setProjectColor(index, key: key) })) {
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

extension EnvironmentValues {
    /// La ventana se ve (`WindowState.isOnScreen`): sin ella, lo que se anima o cuenta segundos se para.
    @Entry var windowIsOnScreen = true
}
