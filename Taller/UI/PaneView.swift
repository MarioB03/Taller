import AppKit
import SwiftUI
import TallerCore

/// Zona de paneles: uno o dos (pantalla dividida). Todas las terminales lanzadas viven en
/// un único `ForEach` estable por sesión, de modo que cambiar de sesión o de panel solo
/// mueve u oculta su vista; nunca la recrea.
struct PaneArea: View {
    let model: AppModel
    let window: WindowState
    let actions: AppActions

    /// Margen de la terminal dentro del panel (el fondo es el mismo que el de la terminal).
    private static let terminalInsets = EdgeInsets(top: 10, leading: 14, bottom: 6, trailing: 8)
    private static let reopenBarHeight: CGFloat = 48
    private static let auxHeaderHeight: CGFloat = 26

    /// Zona de Claude Code y, si la shell auxiliar está a la vista, la suya debajo (38 % del
    /// alto, al menos 140 pt, dejando siempre 120 pt arriba).
    private static func areas(_ content: CGRect, _ session: SessionModel) -> (main: CGRect, aux: CGRect?) {
        guard session.auxVisible, session.auxTerminal != nil, content.height > 260 else { return (content, nil) }
        let auxHeight = min(max(140, (content.height * 0.38).rounded()), content.height - 120)
        let main = CGRect(x: content.minX, y: content.minY, width: content.width, height: content.height - auxHeight)
        let aux = CGRect(x: content.minX, y: main.maxY, width: content.width, height: auxHeight)
        return (main, aux)
    }

    /// Último tamaño de la zona fuera de un gesto de la barra lateral (arrastrar su borde o
    /// plegarla) o de la línea entre paneles. Mientras dura el gesto se sigue usando este: así la
    /// PTY no cambia de filas y columnas en cada fotograma, solo una vez al terminar.
    @State private var settledSize: CGSize = .zero
    /// Reparto entre paneles fuera de un arrastre de la línea que los separa (mismo motivo).
    @State private var settledFraction: Double = 0.5
    /// Hasta 6 carpetas recientes que siguen existiendo, comprobado fuera del hilo principal
    /// (una carpeta en un disco de red o desmontado puede tardar) y no en cada pintado.
    @State private var recentFolders: [String] = []

    private var resizing: Bool { window.sidebarResizing || window.splitResizing }

    var body: some View {
        GeometryReader { proxy in
            // Sin sesiones no hay PTY que proteger.
            let frozen = resizing && !model.sessions.isEmpty && settledSize != .zero
            let size = frozen ? settledSize : proxy.size
            let fraction = window.splitResizing ? settledFraction : window.splitFraction
            let layout = Layout(size: size, isSplit: model.secondary != nil, fraction: fraction)
            // Una vez por pintado: cada terminal buscaba su panel recalculándolos todos.
            let paneList = panes(layout)
            let paneBySession = Dictionary(paneList.map { ($0.session.id, $0) }) { first, _ in first }
            ZStack(alignment: .topLeading) {
                Theme.background

                if model.sessions.isEmpty {
                    emptyState.frame(width: size.width, height: size.height)
                        .task(id: model.recentPaths) {
                            let paths = model.recentPaths
                            recentFolders = await Task.detached(priority: .userInitiated) {
                                Self.existingFolders(paths)
                            }.value
                        }
                } else {
                    // Debajo de las terminales: un clic en el margen da el foco al panel.
                    ForEach(paneList) { pane in
                        paneHitArea(pane)
                    }

                    ForEach(paneList) { pane in
                        paneChrome(pane)
                    }

                    ForEach(model.sessions) { session in
                        if let terminal = session.terminal {
                            terminalView(session, terminal: terminal, pane: paneBySession[session.id], hiddenArea: CGRect(origin: .zero, size: size))
                        }
                    }

                    ForEach(model.sessions) { session in
                        if let aux = session.auxTerminal {
                            auxTerminalView(session, terminal: aux, pane: paneBySession[session.id], hiddenArea: CGRect(origin: .zero, size: size))
                        }
                    }

                    ForEach(paneList) { pane in
                        paneOverlay(pane)
                    }

                    ForEach(paneList) { pane in
                        if !pane.session.folderMissing, let aux = Self.areas(pane.content, pane.session).aux {
                            auxHeader(pane, area: aux)
                        }
                    }

                    if layout.secondary != nil {
                        // Con el reparto en vivo: durante el arrastre la línea sigue al ratón
                        // aunque los paneles conserven el ancho de antes.
                        let left = SessionLayout.splitWidths(
                            total: size.width, fraction: window.splitFraction, minimum: WindowState.splitMinimumWidth
                        ).left
                        SplitResizeHandle(window: window, total: size.width)
                            .frame(width: Theme.sidebarHandleWidth, height: size.height)
                            .position(x: left + 0.5, y: size.height / 2)
                            .zIndex(3.5)
                    }

                    if window.findOpen, let pane = paneList.first(where: \.isFocused),
                       let target = findTarget(pane) {
                        FindBar(terminal: target.terminal, window: window, onClose: actions.closeFind)
                            // Otra sesión u otro panel: barra nueva. Al pasar el teclado de una
                            // terminal a la otra del mismo panel es la misma barra, que cambia de
                            // terminal (y de sitio) sin quitarle el teclado a la que se ha pulsado.
                            .id(pane.session.id)
                            .padding(.top, 8)
                            .padding(.trailing, 12)
                            .frame(width: target.area.width, height: target.area.height, alignment: .topTrailing)
                            .position(x: target.area.midX, y: target.area.midY)
                            .zIndex(4)
                    }
                }
            }
            // Congelado, el contenido conserva su tamaño: si la zona ha encogido, lo que sobra
            // por la derecha se recorta; si ha crecido, el hueco es fondo.
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .onChange(of: proxy.size, initial: true) { _, newSize in
                if !resizing { settledSize = newSize }
            }
            .onChange(of: resizing) { _, resizing in
                if !resizing {
                    settledSize = proxy.size
                    settledFraction = window.splitFraction
                }
            }
            .onChange(of: window.splitFraction, initial: true) { _, newFraction in
                if !window.splitResizing { settledFraction = newFraction }
            }
        }
        .background(Theme.background)
        .clipped()
    }

    /// Con la capa de soltar para dividir encima (la pinta `RootView`), las terminales no tienen el teclado.
    private var splitDropSession: SessionModel? { actions.splitDropSession }

    // MARK: Geometría

    private struct Layout {
        let primary: CGRect
        let secondary: CGRect?
        let hasHeaders: Bool

        init(size: CGSize, isSplit: Bool, fraction: Double) {
            if isSplit {
                let widths = SessionLayout.splitWidths(
                    total: size.width, fraction: fraction, minimum: WindowState.splitMinimumWidth
                )
                primary = CGRect(x: 0, y: 0, width: widths.left, height: size.height)
                secondary = CGRect(x: widths.left + 1, y: 0, width: widths.right, height: size.height)
            } else {
                primary = CGRect(origin: .zero, size: size)
                secondary = nil
            }
            hasHeaders = isSplit
        }

        /// Zona de contenido del panel (sin la cabecera).
        func content(_ pane: CGRect) -> CGRect {
            guard hasHeaders else { return pane }
            let header = Theme.paneHeaderHeight
            return CGRect(x: pane.minX, y: pane.minY + header, width: pane.width, height: max(0, pane.height - header))
        }
    }

    private struct Pane: Identifiable {
        let id: WindowState.Pane
        let session: SessionModel
        let frame: CGRect
        let content: CGRect
        let isFocused: Bool
        let showsHeader: Bool
    }

    private func panes(_ layout: Layout) -> [Pane] {
        var result: [Pane] = []
        let focused = actions.focusedID
        if let s = model.selected {
            result.append(Pane(id: .primary, session: s, frame: layout.primary, content: layout.content(layout.primary),
                               isFocused: s.id == focused, showsHeader: layout.hasHeaders))
        }
        if let s = model.secondary, let frame = layout.secondary {
            result.append(Pane(id: .secondary, session: s, frame: frame, content: layout.content(frame),
                               isFocused: s.id == focused, showsHeader: true))
        }
        return result
    }

    /// Claude Code se ha cerrado pero la shell sigue viva: se ofrece volver a abrirlo. Nunca en
    /// una terminal, que no lo lanza. Tampoco con un programa delante (un `claude` abierto a mano).
    private static func canOpenClaude(_ session: SessionModel) -> Bool {
        session.kind == .claude && session.status == .claudeExited && !session.shellExited && session.terminal != nil
            && !session.programInForeground
    }

    private static func showsBottomBar(_ session: SessionModel) -> Bool {
        session.shellExited || canOpenClaude(session)
    }

    private func terminalRect(in content: CGRect, session: SessionModel) -> CGRect {
        let i = Self.terminalInsets
        let bottom = i.bottom + (Self.showsBottomBar(session) ? Self.reopenBarHeight : 0)
        return CGRect(
            x: content.minX + i.leading,
            y: content.minY + i.top,
            width: max(0, content.width - i.leading - i.trailing),
            height: max(0, content.height - i.top - bottom)
        )
    }

    /// Terminal en la que busca ⌘F y zona sobre la que se dibuja la barra: la shell auxiliar si
    /// está a la vista y tiene el teclado (bajo su cabecera); si no, Claude Code.
    private func findTarget(_ pane: Pane) -> (terminal: TerminalSession, area: CGRect)? {
        let session = pane.session
        let areas = Self.areas(pane.content, session)
        if session.auxFocused, let aux = session.auxTerminal, let area = areas.aux {
            let below = CGRect(x: area.minX, y: area.minY + Self.auxHeaderHeight,
                               width: area.width, height: max(0, area.height - Self.auxHeaderHeight))
            return (aux, below)
        }
        guard let terminal = session.terminal else { return nil }
        return (terminal, areas.main)
    }

    // MARK: Terminales

    @ViewBuilder
    private func terminalView(_ session: SessionModel, terminal: TerminalSession, pane: Pane?, hiddenArea: CGRect) -> some View {
        let isVisible = pane != nil
        // Las ocultas tienen siempre el tamaño de la zona entera (sin dividir ni cabecera),
        // así que dividir o cambiar de sesión no redimensiona su PTY.
        let rect = terminalRect(in: pane.map { Self.areas($0.content, session).main } ?? hiddenArea, session: session)
        // Con ⌘K o ⌘F abiertos el teclado es de su campo de texto, no de la terminal; con la
        // shell auxiliar activa, es de ella.
        let isFocused = pane?.isFocused == true && !window.paletteOpen && !window.newSessionOpen && !window.shortcutsOpen
            && !window.statsOpen
            && splitDropSession == nil
            && !(window.findOpen && window.findFieldFocused)
            && !(session.auxVisible && session.auxFocused)
        TerminalHostView(
            session: terminal,
            isVisible: isVisible,
            isFocused: isFocused,
            onFocusRequest: pane.map { p in {
                // Con Estadísticas encima, el clic es suyo.
                guard !window.statsOpen else { return }
                actions.focus(p.id)
                model.setAuxFocused(false, id: session.id)
            } }
        )
        .id(session.record.id)
        .frame(width: rect.width, height: rect.height)
        .position(x: rect.midX, y: rect.midY)
        .opacity(isVisible ? 1 : 0)
        .allowsHitTesting(isVisible)
        .zIndex(isVisible ? 1 : 0)
        .accessibilityHidden(!isVisible)
    }

    /// Shell auxiliar (⌘J): debajo de Claude Code en el panel de su sesión; oculta, viva.
    @ViewBuilder
    private func auxTerminalView(_ session: SessionModel, terminal: TerminalSession, pane: Pane?, hiddenArea: CGRect) -> some View {
        let auxArea = pane.flatMap { Self.areas($0.content, session).aux }
        let isVisible = auxArea != nil
        let rect: CGRect = {
            guard let auxArea else { return terminalRect(in: hiddenArea, session: session) }
            let i = Self.terminalInsets
            let top = auxArea.minY + Self.auxHeaderHeight + 4
            return CGRect(x: auxArea.minX + i.leading, y: top,
                          width: max(0, auxArea.width - i.leading - i.trailing),
                          height: max(0, auxArea.maxY - i.bottom - top))
        }()
        let isFocused = isVisible && pane?.isFocused == true && session.auxFocused && !window.paletteOpen && !window.newSessionOpen && !window.shortcutsOpen
            && !window.statsOpen
            && splitDropSession == nil
            && !(window.findOpen && window.findFieldFocused)
        TerminalHostView(
            session: terminal,
            isVisible: isVisible,
            isFocused: isFocused,
            onFocusRequest: pane.map { p in {
                guard !window.statsOpen else { return }
                actions.focus(p.id)
                model.setAuxFocused(true, id: session.id)
            } }
        )
        .id("aux-" + session.record.id.uuidString)
        .frame(width: rect.width, height: rect.height)
        .position(x: rect.midX, y: rect.midY)
        .opacity(isVisible ? 1 : 0)
        .allowsHitTesting(isVisible)
        .zIndex(isVisible ? 1 : 0)
        .accessibilityHidden(!isVisible)
    }

    /// Cabecera de la shell auxiliar: separa las dos terminales y dice cuál tiene el teclado.
    private func auxHeader(_ pane: Pane, area: CGRect) -> some View {
        let active = pane.isFocused && pane.session.auxFocused
        return HStack(spacing: 8) {
            Image(systemName: "terminal")
                .font(.system(size: 11))
                .accessibilityHidden(true)
            Text("Shell")
                .font(Theme.chrome(12, .medium))
            Text((pane.session.record.path as NSString).abbreviatingWithTildeInPath)
                .font(Theme.mono(11))
                .foregroundStyle(Theme.tertiaryText)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 8)
            Button {
                actions.focus(pane.id)
                model.toggleAuxShell(pane.session.id)
            } label: {
                Text("⌘J")
                    .font(Theme.mono(11))
                    .foregroundStyle(Theme.mutedText)
            }
            .buttonStyle(.plain)
            .help("Ocultar la shell (sigue abierta)")
            .accessibilityLabel("Ocultar la shell")
        }
        .foregroundStyle(active ? Theme.text : Theme.secondaryText)
        .padding(.horizontal, 14)
        .frame(width: area.width, height: Self.auxHeaderHeight)
        .background(Theme.sidebar)
        .overlay(alignment: .top) {
            Rectangle().fill(active ? Theme.accent : Theme.border).frame(height: active ? 2 : 1)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            actions.focus(pane.id)
            model.setAuxFocused(true, id: pane.session.id)
        }
        .position(x: area.midX, y: area.minY + Self.auxHeaderHeight / 2)
        .zIndex(2)
    }

    // MARK: Cabeceras y estados del panel

    /// Todo el panel, por detrás de la terminal (que tiene su propio clic). Recoge los clics
    /// en el margen de alrededor de la terminal y en zonas vacías.
    private func paneHitArea(_ pane: Pane) -> some View {
        Color.clear
            .contentShape(Rectangle())
            .onTapGesture { actions.focus(pane.id) }
            .frame(width: pane.frame.width, height: pane.frame.height)
            .position(x: pane.frame.midX, y: pane.frame.midY)
            .zIndex(0.5)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private func paneChrome(_ pane: Pane) -> some View {
        ZStack(alignment: .topLeading) {
            // La línea entre paneles la pinta `SplitResizeHandle`.
            if pane.showsHeader {
                PaneHeader(session: pane.session, title: model.rowTitle(for: pane.session.id),
                           colorIndex: model.colorIndex(for: pane.session.id)) {
                    actions.closePane(pane.id)
                }
                    .frame(height: Theme.paneHeaderHeight)
                    .contentShape(Rectangle())
                    .onTapGesture { actions.focus(pane.id) }
                // Siempre está; al coger el foco se abre desde el centro y al perderlo se apaga.
                Rectangle().fill(Theme.accent).frame(height: Theme.focusLineHeight)
                    .scaleEffect(x: pane.isFocused ? 1 : 0.3, anchor: .center)
                    .opacity(pane.isFocused ? 1 : 0)
                    .motion(Theme.Motion.panel, value: pane.isFocused)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .frame(width: pane.frame.width, height: pane.frame.height, alignment: .topLeading)
        .position(x: pane.frame.midX, y: pane.frame.midY)
        .zIndex(2)
    }

    @ViewBuilder
    private func paneOverlay(_ pane: Pane) -> some View {
        let s = pane.session
        if s.folderMissing {
            FolderMissingView(path: s.record.path) { actions.requestClose(s.id) }
                .frame(width: pane.content.width, height: pane.content.height)
                .background(Theme.background)
                .contentShape(Rectangle())
                .onTapGesture { actions.focus(pane.id) }
                .position(x: pane.content.midX, y: pane.content.midY)
                .zIndex(3)
        } else if s.shellExited {
            PaneBottomBar(message: "La sesión ha terminado", buttonTitle: "Reabrir sesión") {
                actions.focus(pane.id)
                model.relaunch(s.id)
            }
            .frame(width: pane.content.width, height: Self.reopenBarHeight)
            .contentShape(Rectangle())
            .onTapGesture { actions.focus(pane.id) }
            .position(x: pane.content.midX, y: Self.areas(pane.content, s).main.maxY - Self.reopenBarHeight / 2)
            .zIndex(3)
        } else if Self.canOpenClaude(s) {
            PaneBottomBar(message: "Claude Code se ha cerrado", buttonTitle: "Abrir Claude Code") {
                actions.focus(pane.id)
                if !model.openClaude(s.id) {
                    window.errorMessage = "Hay un programa abierto en la terminal. Ciérralo antes de abrir Claude Code."
                }
            }
            .frame(width: pane.content.width, height: Self.reopenBarHeight)
            .contentShape(Rectangle())
            .onTapGesture { actions.focus(pane.id) }
            .position(x: pane.content.midX, y: Self.areas(pane.content, s).main.maxY - Self.reopenBarHeight / 2)
            .zIndex(3)
        }
    }

    /// Hasta 6 de `paths` que siguen siendo carpetas en disco.
    private nonisolated static func existingFolders(_ paths: [String]) -> [String] {
        let fm = FileManager.default
        // `lazy`: solo se miran en disco las rutas hasta reunir las seis que se pintan.
        return Array(paths.lazy.filter { path in
            var isDirectory: ObjCBool = false
            return fm.fileExists(atPath: path, isDirectory: &isDirectory) && isDirectory.boolValue
        }.prefix(6))
    }

    private var emptyState: some View {
        let recents = recentFolders
        return VStack(spacing: 14) {
            Text("Ninguna sesión abierta")
                .font(Theme.chrome(15, .semibold))
            Text("Elige la carpeta de un repositorio para abrir Claude Code en ella.")
                .font(Theme.chrome(13))
                .foregroundStyle(Theme.secondaryText)
            if !recents.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Recientes")
                        .font(Theme.chrome(12))
                        .foregroundStyle(Theme.tertiaryText)
                        .padding(.horizontal, 8)
                        .padding(.bottom, 4)
                    ForEach(recents, id: \.self) { path in
                        RecentFolderRow(path: path) {
                            actions.openProject(URL(fileURLWithPath: path, isDirectory: true))
                        }
                    }
                }
                .frame(width: 380)
            }
            HStack(spacing: 10) {
                Button { actions.newSession() } label: {
                    HStack(spacing: 8) {
                        Text("Nueva sesión de Claude…")
                        Text("⌘N")
                            .font(Theme.mono(11))
                            .foregroundStyle(Theme.secondaryText)
                    }
                }
                // Abre el mismo buscador con el selector en Terminal.
                Button("Nueva terminal…") { actions.newSession(kind: .terminal) }
            }
            .controlSize(.large)
            Button(action: actions.toggleShortcuts) {
                Text("Ver atajos ⌘/")
                    .font(Theme.chrome(12))
                    .foregroundStyle(Theme.secondaryText)
            }
            .buttonStyle(.plain)
        }
        .multilineTextAlignment(.center)
        .padding(24)
    }
}

/// Fila plana de una carpeta reciente en la pantalla vacía.
private struct RecentFolderRow: View {
    let path: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        let name = (path as NSString).lastPathComponent
        Button(action: action) {
            HStack(spacing: 10) {
                RepoAvatarView(name: name, size: 22)
                Text(name)
                    .font(Theme.chrome(13, .medium))
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text((path as NSString).abbreviatingWithTildeInPath)
                    .font(Theme.mono(11))
                    .foregroundStyle(Theme.tertiaryText)
                    .lineLimit(1)
                    .truncationMode(.head)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(hovering ? Theme.hoverFill : .clear, in: RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .motion(Theme.Motion.hover, value: hovering)
        .accessibilityLabel("Abrir \(name)")
    }
}

/// Cabecera fina de cada panel en pantalla dividida.
private struct PaneHeader: View {
    let session: SessionModel
    /// El mismo título que su fila de la barra (`AppModel.rowTitle(for:)`).
    let title: String
    /// Color elegido para el avatar; `nil` es el automático.
    var colorIndex: Int? = nil
    /// Quita este panel de la pantalla dividida (la sesión sigue abierta).
    let onClose: () -> Void

    @State private var hovering = false

    private static let closeTitle = "Quitar de la pantalla dividida"

    var body: some View {
        let style = Theme.style(for: session.status)
        HStack(spacing: 8) {
            HStack(spacing: 8) {
                StatusDot(color: style.dot)
                SessionAvatarView(name: session.displayName, kind: session.kind, size: 14, colorIndex: colorIndex)
                Text(title)
                    .font(Theme.chrome(12, .medium))
                    .lineLimit(1)
                if let branch = session.git?.branch {
                    Text(branch)
                        .font(Theme.mono(11))
                        .foregroundStyle(Theme.tertiaryText)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Spacer(minLength: 8)
                Text(SessionText.stateLabel(session.status, kind: session.kind))
                    .font(Theme.chrome(12))
                    .foregroundStyle(style.pillForeground)
                    .lineLimit(1)
            }
            // El × solo se ve al pasar el ratón; con VoiceOver la acción está siempre en la cabecera.
            .accessibilityElement(children: .combine)
            .accessibilityAction(named: Self.closeTitle, onClose)

            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(Theme.mutedText)
                    .frame(width: 18, height: 18)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .opacity(hovering ? 1 : 0)
            .help(Self.closeTitle)
            .accessibilityLabel(Self.closeTitle)
        }
        .padding(.leading, 16)
        .padding(.trailing, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Theme.paneHeaderBorder).frame(height: 1)
        }
        .onHover { hovering = $0 }
        .motion(Theme.Motion.hover, value: hovering)
    }
}

/// Línea entre los dos paneles: se arrastra para repartir el ancho y con doble clic vuelve a
/// mitad y mitad. Mientras se arrastra, `splitResizing` congela las terminales (`PaneArea`): la
/// línea sigue al ratón y las PTY se ajustan una vez, al soltar.
private struct SplitResizeHandle: View {
    let window: WindowState
    /// Ancho de la zona de paneles (incluye el separador de 1 pt).
    let total: CGFloat

    @State private var hovering = false
    /// Ancho del panel izquierdo al empezar el arrastre; `nil` si no se está arrastrando.
    @State private var dragStartLeft: CGFloat?

    /// Cursor de redimensionar: al pasar por encima y durante todo el arrastre (aunque el ratón
    /// se salga del asa al topar con el mínimo).
    private var showsResizeCursor: Bool { hovering || dragStartLeft != nil }

    var body: some View {
        ZStack {
            // Se ilumina al pasar el ratón (más ancha y con acento tenue) y del todo al arrastrar.
            Rectangle()
                .fill(dragStartLeft != nil ? Theme.accent : hovering ? Theme.accent.opacity(0.5) : Theme.border)
                .frame(width: dragStartLeft != nil || hovering ? 2 : 1)
                .motion(Theme.Motion.hover, value: hovering)
                .motion(Theme.Motion.hover, value: dragStartLeft != nil)
            Color.clear
                .frame(width: Theme.sidebarHandleWidth)
                .contentShape(Rectangle())
        }
        .frame(maxHeight: .infinity)
        .onHover { hovering = $0 }
        .onChange(of: showsResizeCursor) { _, shows in
            if shows { NSCursor.resizeLeftRight.push() } else { NSCursor.pop() }
        }
        .onDisappear {
            if showsResizeCursor { NSCursor.pop() }
            if dragStartLeft != nil { window.splitResizing = false }
        }
        .onTapGesture(count: 2) {
            window.splitFraction = 0.5
        }
        .gesture(
            DragGesture(minimumDistance: 1, coordinateSpace: .global)
                .onChanged { value in
                    let available = max(0, total - 1)
                    let minimum = WindowState.splitMinimumWidth
                    // Sin sitio para los dos mínimos el reparto es fijo (mitad y mitad).
                    guard available >= 2 * minimum else { return }
                    let start = dragStartLeft ?? SessionLayout.splitWidths(
                        total: total, fraction: window.splitFraction, minimum: minimum
                    ).left
                    if dragStartLeft == nil {
                        dragStartLeft = start
                        window.splitResizing = true
                    }
                    let left = min(max(start + value.translation.width, minimum), available - minimum)
                    window.splitFraction = Double(left / available)
                }
                .onEnded { _ in
                    dragStartLeft = nil
                    window.splitResizing = false
                }
        )
        .accessibilityHidden(true)
    }
}

/// Panel de una sesión cuya carpeta ya no existe.
private struct FolderMissingView: View {
    let path: String
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "folder.badge.questionmark")
                .font(.system(size: 28))
                .foregroundStyle(Theme.secondaryText)
                .accessibilityHidden(true)
            Text("La carpeta ya no existe")
                .font(Theme.chrome(15, .semibold))
            Text(path)
                .font(Theme.mono(12))
                .foregroundStyle(Theme.tertiaryText)
                .textSelection(.enabled)
                .lineLimit(2)
                .truncationMode(.middle)
            Button("Cerrar sesión", action: onClose)
                .padding(.top, 6)
        }
        .multilineTextAlignment(.center)
        .padding(24)
    }
}

/// Barra al pie del panel: la shell ha terminado, o Claude Code se ha cerrado en una shell viva.
private struct PaneBottomBar: View {
    let message: String
    let buttonTitle: String
    let action: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Text(message)
                .font(Theme.chrome(13))
                .foregroundStyle(Theme.secondaryText)
            Spacer(minLength: 0)
            Button(buttonTitle, action: action)
        }
        .padding(.horizontal, 16)
        .background(Theme.searchBackground)
        .overlay(alignment: .top) {
            Rectangle().fill(Theme.border).frame(height: 1)
        }
    }
}
