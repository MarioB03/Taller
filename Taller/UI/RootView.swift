import AppKit
import SwiftUI
import TallerCore

/// Raíz de la ventana: barra lateral, barra superior, paneles y ⌘K.
struct RootView: View {
    let model: AppModel
    let window: WindowState
    let player: PlayerModel
    @Environment(\.openWindow) private var openWindow

    private var actions: AppActions { AppActions(model: model, window: window) }

    private struct ChangesTrigger: Equatable {
        let id: UUID
        let gitChecks: Int
    }

    /// `nil` con el panel cerrado: así no se pregunta a git por nada que no se ve.
    private var changesTrigger: ChangesTrigger? {
        guard window.changesOpen, let focused = actions.focused else { return nil }
        return ChangesTrigger(id: focused.id, gitChecks: focused.gitChecks)
    }

    private var mainColumn: some View {
        VStack(spacing: 0) {
            if let focused = actions.focused {
                SessionToolbar(session: focused, isSplit: model.isSplit,
                               sessionCount: model.sessions.count,
                               colorIndex: model.colorIndex(for: focused.id),
                               sidebarCollapsed: window.sidebarCollapsed, actions: actions,
                               recentPaths: model.recentPaths)
            } else {
                // Sin sesión, el botón de la barra lateral sigue ahí para poder volver a abrirla.
                HStack(spacing: 0) {
                    SidebarToggleButton(collapsed: window.sidebarCollapsed, action: actions.toggleSidebar)
                    Spacer(minLength: 0)
                }
                .padding(.leading, window.sidebarCollapsed ? Theme.trafficLightsWidth : 12)
                .frame(height: Theme.toolbarHeight)
            }
            Rectangle().fill(Theme.border).frame(height: 1)
            PaneArea(model: model, window: window, actions: actions)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // Encima y no en lugar de las terminales: quitarlas o esconderlas cambiaría el tamaño
        // de su PTY. Mientras tanto no tienen el teclado (`PaneArea`).
        .overlay {
            if window.statsOpen {
                StatsPage(stats: model.usageStats, app: model, actions: actions, isOnScreen: window.isOnScreen)
                    .transition(.opacity.combined(with: .scale(scale: 0.99)))
            }
        }
        .motion(Theme.Motion.quick, value: window.statsOpen)
    }

    /// Qué capa flotante hay abierta: las tres se excluyen y entran y salen con la misma animación.
    private enum Floating: Equatable { case none, palette, newSession, shortcuts }

    private var floating: Floating {
        if window.paletteOpen { return .palette }
        if window.newSessionOpen { return .newSession }
        if window.shortcutsOpen { return .shortcuts }
        return .none
    }

    /// Qué se pinta en el hueco de la derecha. Los dos necesitan sesión con foco: el visor es el
    /// de esa sesión, y si no tiene, no hay panel.
    private enum RightContent { case changes(SessionModel), file(FileViewerModel) }

    private var rightContent: RightContent? {
        switch window.rightPanel {
        case .none: nil
        case .changes: actions.focused.map(RightContent.changes)
        case .file: actions.focused.flatMap { window.fileViewers[$0.id] }.map(RightContent.file)
        }
    }

    /// Ancho del panel en una zona de `available` puntos. El del visor es el guardado, pero sin
    /// quitarles a las terminales su mínimo (si no, con una ventana más estrecha que la de cuando
    /// se ensanchó, el visor se saldría por la izquierda) ni pasar de la zona entera.
    private func rightWidth(_ content: RightContent, available: CGFloat) -> CGFloat {
        switch content {
        case .changes: ChangesPanel.width
        case .file: fileViewerMaxWidth(available: available).map { min(window.fileViewerWidth, $0) } ?? 0
        }
    }

    private func fileViewerMaxWidth(available: CGFloat) -> CGFloat? {
        let beside = available - Self.minimumPaneWidth - 1
        return min(available, max(FileViewerWidth.minimum, beside))
    }

    private func rightPanel(_ content: RightContent, available: CGFloat) -> some View {
        HStack(spacing: 0) {
            Rectangle().fill(Theme.border).frame(width: 1)
            switch content {
            case .changes(let session):
                ChangesPanel(session: session, changes: window.changes) {
                    actions.setChangesOpen(false)
                }
            case .file(let viewer):
                let width = rightWidth(content, available: available)
                FileViewerPanel(viewer: viewer, width: width, onClose: actions.closeRightPanel)
                    // Una vista por visor: al cambiar de sesión se vigila el nuevo y se suelta el otro.
                    .id(ObjectIdentifier(viewer))
                    .overlay(alignment: .leading) {
                        FileViewerResizeHandle(window: window, shownWidth: width,
                                               maxWidth: fileViewerMaxWidth(available: available) ?? width)
                    }
            }
        }
    }

    /// Ancho mínimo que se deja a las terminales al abrir el panel de cambios. Si no cabe a su
    /// lado, el panel se superpone por la derecha en vez de estrecharlas.
    private static let minimumPaneWidth: CGFloat = 520

    var body: some View {
        HStack(spacing: 0) {
            if !window.sidebarCollapsed {
                SidebarView(model: model, actions: actions, player: player)
                    .environment(\.windowIsOnScreen, window.isOnScreen)
                    .frame(width: window.sidebarWidth)
                    .overlay(alignment: .trailing) {
                        Rectangle().fill(Theme.border).frame(width: 1)
                    }
                    .overlay(alignment: .trailing) {
                        SidebarResizeHandle(window: window)
                    }
                    .transition(.move(edge: .leading))
            }

            GeometryReader { proxy in
                let panel = rightContent
                let panelWidth = panel.map { rightWidth($0, available: proxy.size.width) } ?? 0
                let beside = proxy.size.width - panelWidth - 1 >= Self.minimumPaneWidth
                HStack(spacing: 0) {
                    mainColumn
                    if let panel, beside {
                        rightPanel(panel, available: proxy.size.width)
                            .transition(.move(edge: .trailing).combined(with: .opacity))
                    }
                }
                .overlay(alignment: .trailing) {
                    if let panel, !beside {
                        rightPanel(panel, available: proxy.size.width)
                            .shadow(color: .black.opacity(0.12), radius: 2, x: -1)
                            .shadow(color: .black.opacity(0.28), radius: 18, x: -6)
                            .transition(.move(edge: .trailing).combined(with: .opacity))
                    }
                }
                // Capa para soltar una sesión y dividir: sobre la zona de terminales (debajo de la
                // barra superior), por encima de Estadísticas y del panel de cambios superpuesto.
                .overlay(alignment: .topLeading) {
                    if let dragged = actions.splitDropSession {
                        let width = panel != nil && beside
                            ? proxy.size.width - panelWidth - 1
                            : proxy.size.width
                        // Por layout (no offset) para que el área de soltar y lo que se ve coincidan.
                        SplitDropOverlay(session: dragged, title: model.rowTitle(for: dragged.id), actions: actions)
                            .frame(width: max(0, width), height: max(0, proxy.size.height - Theme.toolbarHeight - 1))
                            .padding(.top, Theme.toolbarHeight + 1)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    }
                }
            }
        }
        // Panel de cambios: sigue a la sesión con foco y se recarga cuando cambia su estado de git.
        .onChange(of: changesTrigger, initial: true) { _, trigger in
            guard let trigger, let focused = actions.focused else { return }
            window.changes.show(sessionID: trigger.id, path: focused.record.path)
        }
        .background(Theme.background)
        .foregroundStyle(Theme.text)
        .overlay {
            // El fondo oscuro entra y sale con un fundido; la tarjeta además crece al entrar
            // (`floatingCard`).
            ZStack {
                switch floating {
                case .palette:
                    CommandPalette(model: model, actions: actions).transition(.opacity)
                case .newSession:
                    NewSessionPalette(model: model, actions: actions).transition(.opacity)
                case .shortcuts:
                    ShortcutsSheet(actions: actions).transition(.opacity)
                case .none:
                    EmptyView()
                }
            }
            .motion(Theme.Motion.quick, value: floating)
        }
        .ignoresSafeArea(.container, edges: .top)
        .background(MainWindowAccessor(windowState: window))
        .onAppear {
            let open = openWindow
            AppDelegate.openMainWindow = { open(id: "main") }
            window.refreshVisibility()
        }
        .onDisappear {
            window.refreshVisibility(closing: true)
        }
        .onChange(of: window.isOnScreen, initial: true) { _, onScreen in
            player.setOnScreen(onScreen)
        }
        // ⌘clic en una ruta de una terminal (`TerminalFileOpener.show`).
        .onReceive(NotificationCenter.default.publisher(for: .tallerShowFile)) { note in
            guard let file = note.object as? TerminalLink.Resolved else { return }
            actions.showFile(file)
        }
        .onChange(of: model.isSplit) { _, isSplit in
            if !isSplit { window.focusedPane = .primary }
        }
        .alert(
            "¿Cerrar la sesión?",
            isPresented: Binding(
                get: { window.pendingClose != nil },
                set: { if !$0 { window.pendingClose = nil } }
            ),
            presenting: window.pendingClose.flatMap(model.session)
        ) { session in
            Button("Cerrar sesión", role: .destructive) {
                actions.close(session.id)
            }
            Button("Cancelar", role: .cancel) {}
        } message: { session in
            Text("Claude Code está trabajando en \(session.displayName). Si cierras la sesión, se detendrá.")
        }
        .modifier(SessionSheets(model: model, window: window))
        .alert(
            "¿Eliminar el worktree?",
            isPresented: Binding(
                get: { window.pendingWorktreeRemoval != nil },
                set: { if !$0 { window.pendingWorktreeRemoval = nil } }
            ),
            presenting: window.pendingWorktreeRemoval.flatMap(model.session)
        ) { session in
            Button("Cerrar y eliminar", role: .destructive) {
                actions.removeWorktree(session.id)
            }
            Button("Cancelar", role: .cancel) {}
        } message: { session in
            Text("Se cerrará la sesión y se borrará la carpeta \(session.record.path). La rama \(session.git?.branch ?? "") se conserva. Si hay cambios sin commitear, git no lo permitirá.")
        }
        .alert(
            "No se ha podido completar",
            isPresented: Binding(
                get: { window.errorMessage != nil },
                set: { if !$0 { window.errorMessage = nil } }
            ),
            presenting: window.errorMessage
        ) { _ in
            Button("Aceptar", role: .cancel) {}
        } message: { message in
            Text(message)
        }
    }
}

/// Asa del borde derecho de la barra lateral: se arrastra para cambiar el ancho y con doble
/// clic vuelve al de siempre. Mientras se arrastra, `sidebarResizing` congela el tamaño de las
/// terminales (`PaneArea`): la PTY se ajusta una vez, al soltar.
private struct SidebarResizeHandle: View {
    let window: WindowState

    @State private var hovering = false
    /// Ancho al empezar el arrastre; `nil` si no se está arrastrando.
    @State private var dragStartWidth: Double?

    /// Cursor de redimensionar: al pasar por encima y durante todo el arrastre (aunque el ratón
    /// se salga del asa al topar con el mínimo o el máximo).
    private var showsResizeCursor: Bool { hovering || dragStartWidth != nil }

    var body: some View {
        Color.clear
            .frame(width: Theme.sidebarHandleWidth)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            // El borde se ilumina al pasar el ratón y del todo al arrastrar, como el de los paneles.
            .overlay(alignment: .trailing) {
                Rectangle()
                    .fill(Theme.accent.opacity(dragStartWidth != nil ? 1 : 0.5))
                    .frame(width: 2)
                    .opacity(showsResizeCursor ? 1 : 0)
                    .motion(Theme.Motion.hover, value: showsResizeCursor)
                    .allowsHitTesting(false)
            }
            .onHover { hovering = $0 }
            .onChange(of: showsResizeCursor) { _, shows in
                if shows { NSCursor.resizeLeftRight.push() } else { NSCursor.pop() }
            }
            .onDisappear {
                if showsResizeCursor { NSCursor.pop() }
                if dragStartWidth != nil { window.sidebarResizing = false }
            }
            .onTapGesture(count: 2) {
                window.resizeSidebar(to: SidebarWidth.standard)
            }
            .gesture(
                DragGesture(minimumDistance: 1, coordinateSpace: .global)
                    .onChanged { value in
                        let start = dragStartWidth ?? window.sidebarWidth
                        if dragStartWidth == nil {
                            dragStartWidth = start
                            // Anula el reset pendiente de un ⌃⌘S reciente: el arrastre manda.
                            window.sidebarAnimationID &+= 1
                            window.sidebarResizing = true
                        }
                        window.resizeSidebar(to: start + value.translation.width)
                    }
                    .onEnded { _ in
                        dragStartWidth = nil
                        window.sidebarResizing = false
                    }
            )
            .accessibilityHidden(true)
    }
}

/// Borde izquierdo del visor de ficheros: se arrastra para cambiar su ancho; doble clic lo
/// devuelve al estándar. Como en la barra lateral, las terminales no cambian de tamaño hasta soltar
/// (`sidebarResizing` congela `PaneArea` en los dos casos).
private struct FileViewerResizeHandle: View {
    let window: WindowState
    /// El ancho que se ve (el guardado, recortado a la ventana) y el máximo que cabe.
    let shownWidth: CGFloat
    let maxWidth: CGFloat

    @State private var hovering = false
    @State private var dragStartWidth: Double?

    private var showsResizeCursor: Bool { hovering || dragStartWidth != nil }

    var body: some View {
        Color.clear
            .frame(width: Theme.sidebarHandleWidth)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .overlay(alignment: .leading) {
                Rectangle()
                    .fill(Theme.accent.opacity(dragStartWidth != nil ? 1 : 0.5))
                    .frame(width: 2)
                    .opacity(showsResizeCursor ? 1 : 0)
                    .motion(Theme.Motion.hover, value: showsResizeCursor)
                    .allowsHitTesting(false)
            }
            .onHover { hovering = $0 }
            .onChange(of: showsResizeCursor) { _, shows in
                if shows { NSCursor.resizeLeftRight.push() } else { NSCursor.pop() }
            }
            .onDisappear {
                if showsResizeCursor { NSCursor.pop() }
                if dragStartWidth != nil { window.sidebarResizing = false }
            }
            .onTapGesture(count: 2) {
                window.resizeFileViewer(to: FileViewerWidth.standard)
            }
            .gesture(
                DragGesture(minimumDistance: 1, coordinateSpace: .global)
                    .onChanged { value in
                        let start = dragStartWidth ?? Double(shownWidth)
                        if dragStartWidth == nil {
                            dragStartWidth = start
                            window.sidebarResizing = true
                        }
                        // El borde está a la izquierda: arrastrar hacia la izquierda ensancha.
                        window.resizeFileViewer(to: min(start - value.translation.width, Double(maxWidth)))
                    }
                    .onEnded { _ in
                        dragStartWidth = nil
                        window.sidebarResizing = false
                    }
            )
            .accessibilityHidden(true)
    }
}

/// Hojas que actúan sobre una sesión (argumentos, nombre, worktree, retomar). Van aparte del
/// `body` de `RootView` para que el compilador lo tipe en un tiempo razonable.
private struct SessionSheets: ViewModifier {
    let model: AppModel
    let window: WindowState

    func body(content: Content) -> some View {
        content
            .sheet(item: Binding(
                get: { window.editingArguments.flatMap(model.session) },
                set: { if $0 == nil { window.editingArguments = nil } }
            )) { session in
                ArgumentsSheet(
                    session: session,
                    initial: model.claudeArguments(for: session.id) ?? "",
                    onSave: { model.setClaudeArguments($0, for: session.id) }
                )
            }
            .sheet(item: Binding(
                get: { window.renaming.flatMap(model.session) },
                set: { if $0 == nil { window.renaming = nil } }
            )) { session in
                RenameSheet(
                    session: session,
                    initial: model.customName(for: session.id) ?? "",
                    onSave: { model.setCustomName($0, for: session.id) }
                )
            }
            .sheet(item: Binding(
                get: { window.worktreeSource.flatMap(model.session) },
                set: { if $0 == nil { window.worktreeSource = nil } }
            )) { session in
                WorktreeSheet(session: session, kind: window.worktreeKind) { branch in
                    let created = await model.createWorktree(from: session.id, branch: branch,
                                                             kind: window.worktreeKind)
                    if created == nil { window.focusedPane = .primary }
                    return created
                }
            }
            .sheet(item: Binding(
                get: { window.resumeSource.flatMap(model.session) },
                set: { if $0 == nil { window.resumeSource = nil } }
            )) { session in
                ConversationsSheet(
                    session: session,
                    openConversationIDs: model.openConversationIDs
                ) { conversationID in
                    model.openConversation(folder: session.record.path, conversationID: conversationID,
                                           parent: session.id)
                    window.focusedPane = .primary
                }
            }
    }
}
