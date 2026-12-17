import AppKit
import SwiftUI
import TallerCore

/// Acciones compartidas por los menús, los atajos, la barra lateral, la barra superior y ⌘K.
@MainActor
struct AppActions {
    let model: AppModel
    let window: WindowState

    /// Sesión del panel con foco.
    var focusedID: UUID? {
        window.focusedPane == .secondary && model.isSplit ? model.secondaryID : model.selectedID
    }

    var focused: SessionModel? { focusedID.flatMap(model.session) }

    /// Cierra ⌘K y el buscador de ⌘N: cualquier acción que cambie lo que hay debajo los cierra,
    /// para que su monitor de teclado no se quede con ↑↓↵esc de otro campo.
    func dismissOverlays() {
        window.paletteOpen = false
        window.newSessionOpen = false
        window.shortcutsOpen = false
    }

    func select(_ id: UUID) {
        model.select(id)
        window.focusedPane = .primary
        window.statsOpen = false
        dismissOverlays()
        // Al cambiar de sesión lo normal es escribirle a Claude, no seguir buscando.
        window.findOpen = false
    }

    /// ⌘1…⌘9. Con la ventana cerrada, la vuelve a mostrar y luego selecciona.
    func selectNumber(_ n: Int) {
        guard let s = model.sessions.first(where: { model.shortcutNumber(for: $0.id) == n }) else { return }
        showWindowIfHidden()
        select(s.id)
    }

    /// Con la ventana cerrada (botón rojo) las sesiones siguen vivas pero no se ven: nada
    /// que cierre o cambie lo que el usuario no ve debe actuar entonces.
    private var windowIsVisible: Bool { window.mainWindowIsVisible }

    /// Abre la hoja de argumentos de Claude Code de la sesión. Una terminal no tiene.
    func editArguments(_ id: UUID) {
        guard windowIsVisible, model.session(id)?.recordKind == .claude else { return }
        dismissOverlays()
        window.findOpen = false
        window.editingArguments = id
    }

    /// Abre la hoja para ponerle nombre a la sesión.
    func rename(_ id: UUID) {
        guard windowIsVisible else { return }
        dismissOverlays()
        window.findOpen = false
        window.renaming = id
    }

    /// ⌘F: abre la barra de búsqueda del panel con foco (o le devuelve el foco si ya está).
    func openFind() {
        // Con el foco en el texto del visor de ficheros, busca ahí (barra de macOS).
        if let viewer = ViewerTextView.focused {
            viewer.perform(.showFindInterface)
            return
        }
        guard windowIsVisible, focused?.terminal != nil else { return }
        dismissOverlays()
        if window.findOpen {
            window.findFocusRequest &+= 1
        } else {
            window.findOpen = true
        }
    }

    /// ⌘G (más arriba) y ⌘⇧G (más abajo). Abre la barra si estaba cerrada.
    func findAgain(_ step: WindowState.FindStep) {
        if let viewer = ViewerTextView.focused {
            viewer.perform(step == .up ? .previousMatch : .nextMatch)
            return
        }
        guard windowIsVisible, focused?.terminal != nil else { return }
        if !window.findOpen {
            openFind()
            return
        }
        window.findStep = step
    }

    /// esc o la ✕ de la barra: la cierra y la terminal recupera el teclado.
    func closeFind() {
        window.findOpen = false
    }

    /// ⌘⇧A: salta a la siguiente sesión que espera respuesta (tras la del panel con foco).
    /// Si está en el panel derecho, solo le da el foco; si no, la abre en el principal.
    func selectNextWaiting() {
        guard let id = model.nextWaiting(after: focusedID) else { return }
        showWindowIfHidden()
        dismissOverlays()
        if model.isSplit && model.secondaryID == id {
            window.findOpen = false
            window.focusedPane = .secondary
        } else {
            select(id)
        }
    }

    /// Muestra la ventana si estaba cerrada. Devuelve `true` si estaba cerrada.
    @discardableResult
    private func showWindowIfHidden() -> Bool {
        guard !windowIsVisible else { return false }
        AppDelegate.showMainWindow()
        return true
    }

    /// ⌘N: abre el buscador de carpetas (recientes y la carpeta de proyectos de Ajustes). Con la ventana cerrada, la
    /// muestra y lo abre en la siguiente vuelta del bucle, cuando ya es la ventana clave. El
    /// selector del buscador empieza en `kind` ("Nueva terminal…" lo abre con Terminal).
    func newSession(kind: SessionKind = .claude) {
        window.paletteOpen = false
        window.shortcutsOpen = false
        window.findOpen = false
        showWindowIfHidden()
        // En la siguiente vuelta: con la ventana ya clave y ⌘K (y su monitor de teclado) cerrado.
        let window = window
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                window.newSessionKind = kind
                window.newSessionOpen = true
            }
        }
    }

    /// Abre una sesión nueva (Claude Code o terminal) en la carpeta elegida en el buscador.
    func openProject(_ url: URL, kind: SessionKind = .claude) {
        window.newSessionOpen = false
        model.openFolder(url, kind: kind)
        window.focusedPane = .primary
    }

    /// "Abrir terminal aquí": terminal nueva en la carpeta (o worktree) de la sesión, en su
    /// mismo proyecto y con el teclado.
    func openTerminal(nextTo id: UUID) {
        guard windowIsVisible, model.openTerminal(nextTo: id) != nil else { return }
        dismissOverlays()
        window.findOpen = false
        window.statsOpen = false
        window.focusedPane = .primary
    }

    /// "Otra carpeta…": el panel del Finder, en la siguiente vuelta del bucle, cuando el buscador
    /// ya se ha cerrado y quitado su monitor de teclado. La carpeta se abre como `kind`.
    func openOtherFolder(kind: SessionKind = .claude) {
        window.newSessionOpen = false
        DispatchQueue.main.async {
            MainActor.assumeIsolated { runOpenPanel(kind: kind) }
        }
    }

    private func runOpenPanel(kind: SessionKind) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Abrir"
        panel.message = "Elige la carpeta del repositorio"
        panel.directoryURL = BrowseLocation.current()
        guard panel.runModal() == .OK, let url = panel.url else { return }
        showWindowIfHidden()
        model.openFolder(url, kind: kind)
        window.focusedPane = .primary
    }

    /// ⌘D. Con una sola sesión o con la ventana cerrada no hace nada.
    func toggleSplit() {
        guard windowIsVisible else { return }
        dismissOverlays()
        guard model.splitActionTitle != nil else { return }
        model.toggleSplit()
        if !model.isSplit { window.focusedPane = .primary }
    }

    /// × de la cabecera de un panel: lo quita de la pantalla dividida y el otro queda a pantalla
    /// completa, con el foco.
    func closePane(_ pane: WindowState.Pane) {
        // La barra de búsqueda solo sigue si su panel (el principal) se queda igual.
        if pane == .primary || window.focusedPane == .secondary { window.findOpen = false }
        model.closePane(pane)
        window.focusedPane = .primary
    }

    /// Sesión que se arrastra desde la barra, si hay con qué dividir: mientras tanto se pinta la
    /// capa para soltarla en una mitad. Solo existe durante ese arrastre, así que arrastrar
    /// ficheros o imágenes sigue llegando a la terminal.
    var splitDropSession: SessionModel? {
        guard model.sessions.count >= 2, let id = window.draggingSession else { return nil }
        return model.session(id)
    }

    /// Soltar una sesión de la barra en una mitad de la zona de terminales: divide la pantalla
    /// con ella en esa mitad y le da el teclado. Devuelve `true` si se ha aplicado.
    @discardableResult
    func dropForSplit(_ id: UUID, side: PaneSide) -> Bool {
        window.draggingSession = nil
        guard let split = model.splitDrop(id, side: side),
              model.applySplit(primary: split.primary, secondary: split.secondary)
        else { return false }
        window.focusedPane = side == .left ? .primary : .secondary
        window.statsOpen = false
        dismissOverlays()
        // Como al cambiar de sesión: el foco va a la mitad soltada, no a la búsqueda.
        window.findOpen = false
        return true
    }

    /// ⌘K. Con la ventana cerrada, la muestra y abre ⌘K en la siguiente vuelta del bucle,
    /// cuando ya es la ventana clave (el monitor de teclado de ⌘K se ata a ella).
    func togglePalette() {
        if showWindowIfHidden() {
            let window = window
            DispatchQueue.main.async {
                MainActor.assumeIsolated { window.paletteOpen = true }
            }
            return
        }
        window.paletteOpen.toggle()
        if window.paletteOpen {
            window.findOpen = false
            window.newSessionOpen = false
            window.shortcutsOpen = false
        }
    }

    /// ⌘/: abre o cierra la hoja de atajos. Con la ventana cerrada, la muestra y la abre en la
    /// siguiente vuelta del bucle, cuando ya es la ventana clave.
    func toggleShortcuts() {
        if showWindowIfHidden() {
            let window = window
            DispatchQueue.main.async {
                MainActor.assumeIsolated { window.shortcutsOpen = true }
            }
            return
        }
        window.shortcutsOpen.toggle()
        if window.shortcutsOpen {
            window.paletteOpen = false
            window.newSessionOpen = false
            window.findOpen = false
        }
    }

    /// ⌘[ y ⌘].
    func focus(_ pane: WindowState.Pane) {
        guard pane == .primary || model.isSplit else { return }
        // La barra de búsqueda es del panel con foco: cambiar de panel la cierra.
        if pane != window.focusedPane { window.findOpen = false }
        window.focusedPane = pane
    }

    /// ⌘W: cierra la sesión con foco; si está trabajando, pide confirmación.
    /// Solo si la ventana clave es la principal y está visible; con otra ventana delante
    /// (Ajustes, por ejemplo) hace el cierre normal de esa ventana.
    func closeFocused() {
        let key = NSApp.keyWindow
        switch SessionLayout.closeCommand(
            mainVisible: windowIsVisible,
            keyIsMain: window.isMainWindow(key),
            hasKeyWindow: key != nil
        ) {
        case .closeSession:
            if window.paletteOpen || window.newSessionOpen || window.shortcutsOpen {
                dismissOverlays()
                return
            }
            guard let id = focusedID else { return }
            requestClose(id)
        case .closeKeyWindow:
            key?.performClose(nil)
        case .nothing:
            break
        }
    }

    /// Nunca cierra nada con la ventana cerrada.
    func requestClose(_ id: UUID) {
        guard windowIsVisible else { return }
        if model.requestClose(id) {
            window.pendingClose = id
        } else {
            close(id)
        }
    }

    func close(_ id: UUID) {
        guard windowIsVisible else { return }
        if id == focusedID { window.findOpen = false }
        model.close(id)
        if !model.isSplit { window.focusedPane = .primary }
    }

    /// Cierra todas las sesiones del proyecto. La confirmación (si alguna trabaja) la pide quien
    /// llama, con `model.closeProjectNeedsConfirmation(_:)`.
    func closeProject(_ key: String) {
        guard windowIsVisible else { return }
        if let focusedID, model.projectKey(for: focusedID) == key { window.findOpen = false }
        model.closeProject(key)
        if !model.isSplit { window.focusedPane = .primary }
    }

    /// Sesión nueva de `kind` en la carpeta principal del proyecto (el `+` de su cabecera).
    func newSession(inProject key: String, kind: SessionKind) {
        guard windowIsVisible else { return }
        dismissOverlays()
        window.findOpen = false
        window.statsOpen = false
        model.newSession(inProject: key, kind: kind)
        window.focusedPane = .primary
    }

    // MARK: Shell auxiliar, prompts y worktrees

    /// ⌘J: muestra u oculta la shell auxiliar de la sesión con foco.
    func toggleAuxShell() {
        guard windowIsVisible, let id = focusedID, let s = model.session(id), s.terminal != nil else { return }
        dismissOverlays()
        window.findOpen = false
        model.toggleAuxShell(id)
    }

    func canSendPrompt(to session: SessionModel) -> Bool {
        model.canSendPrompt(to: session)
    }

    func canSendCommand(to session: SessionModel) -> Bool {
        model.canSendCommand(to: session)
    }

    /// Envía una orden de contexto a una sesión concreta (la que mostraba el menú o el diálogo),
    /// no a la que tenga el foco al pulsar: entre medias el foco puede haber cambiado.
    func sendCommand(_ command: String, to id: UUID) {
        dismissOverlays()
        model.sendCommand(command, to: id)
    }

    /// Envía un prompt rápido de ⌘K a la sesión con foco.
    func sendPrompt(_ text: String) {
        dismissOverlays()
        guard let id = focusedID else { return }
        model.sendPrompt(text, to: id)
    }

    /// Ruta de la barra de una sesión de terminal: hace el `cd` en su shell.
    func changeDirectory(to url: URL, for id: UUID) {
        dismissOverlays()
        model.changeDirectory(to: url, for: id)
    }

    /// «Otra carpeta…» de la ruta de la terminal: panel del Finder en su carpeta y `cd` a la
    /// elegida. En la siguiente vuelta del bucle, con el menú ya cerrado.
    func chooseDirectory(for id: UUID) {
        guard let session = model.session(id) else { return }
        let start = URL(fileURLWithPath: session.record.path, isDirectory: true)
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                let panel = NSOpenPanel()
                panel.canChooseDirectories = true
                panel.canChooseFiles = false
                panel.allowsMultipleSelection = false
                panel.prompt = "Ir"
                panel.message = "Elige la carpeta a la que hacer cd"
                panel.directoryURL = start
                guard panel.runModal() == .OK, let url = panel.url else { return }
                self.changeDirectory(to: url, for: id)
            }
        }
    }

    /// Abre la hoja para crear un worktree del repo de la sesión; en él se abrirá una sesión de
    /// `kind`.
    func newWorktree(from id: UUID, kind: SessionKind = .claude) {
        guard windowIsVisible else { return }
        dismissOverlays()
        window.findOpen = false
        window.worktreeKind = kind
        window.worktreeSource = id
    }

    /// Abre la hoja para retomar una conversación antigua de la carpeta de la sesión. Una
    /// terminal no tiene conversaciones.
    func resumeConversation(from id: UUID) {
        guard windowIsVisible, model.session(id)?.kind == .claude else { return }
        dismissOverlays()
        window.findOpen = false
        window.resumeSource = id
    }

    /// Pide confirmación para cerrar la sesión y quitar su worktree.
    func requestRemoveWorktree(_ id: UUID) {
        guard windowIsVisible, model.session(id)?.git?.isLinkedWorktree == true else { return }
        window.pendingWorktreeRemoval = id
    }

    func removeWorktree(_ id: UUID) {
        guard windowIsVisible else { return }
        if id == focusedID { window.findOpen = false }
        let window = window
        let model = model
        Task { @MainActor in
            if let error = await model.removeWorktree(id) { window.errorMessage = error }
            if !model.isSplit { window.focusedPane = .primary }
        }
    }

    func openInXcode(_ session: SessionModel) {
        guard let url = session.xcodeProject else { return }
        NSWorkspace.shared.open(url)
    }

    func openInFinder(_ session: SessionModel) {
        NSWorkspace.shared.open(URL(fileURLWithPath: session.record.path, isDirectory: true))
    }

    /// ⌘⇧D o clic en el resumen de cambios de la barra superior.
    func toggleChanges() {
        guard windowIsVisible else { return }
        setChangesOpen(!window.changesOpen)
    }

    /// Abre o cierra el panel de cambios deslizándolo desde la derecha. Abrirlo sustituye al
    /// visor de ficheros; cerrarlo no toca el visor.
    func setChangesOpen(_ open: Bool) {
        guard window.changesOpen != open else { return }
        setRightPanel(open ? .changes : .none)
    }

    /// ⌘clic en una ruta de la terminal: la enseña en el visor de la derecha (un fichero en su
    /// línea, o el contenido de una carpeta), en lugar del panel de cambios si estaba abierto.
    func showFile(_ file: TerminalLink.Resolved) {
        showWindowIfHidden()
        window.statsOpen = false
        var isDirectory: ObjCBool = false
        let exists = FileManager.default.fileExists(atPath: file.path, isDirectory: &isDirectory)
        let location: FileLocation = exists && isDirectory.boolValue
            ? .directory(path: file.path)
            : .file(path: file.path, line: file.line)
        guard let focused else { return }
        // Los visores de sesiones ya cerradas sobran.
        let alive = Set(model.sessions.map(\.id))
        for id in window.fileViewers.keys where !alive.contains(id) { window.removeFileViewer(for: id) }
        let viewer = window.fileViewer(for: focused.id)
        viewer.baseDirectory = focused.record.path
        viewer.open(location)
        setRightPanel(.file)
    }

    /// Cierra lo que haya en el hueco de la derecha. El visor de la sesión con foco se olvida:
    /// el siguiente ⌘clic empieza de cero.
    func closeRightPanel() {
        if window.rightPanel == .file, let focused { window.removeFileViewer(for: focused.id) }
        setRightPanel(.none)
    }

    private func setRightPanel(_ panel: WindowState.RightPanel) {
        guard window.rightPanel != panel else { return }
        let window = window
        // Cambiar de un panel a otro no mueve el borde de las terminales: sin animación.
        guard window.rightPanel == .none || panel == .none else {
            window.rightPanel = panel
            return
        }
        animatePanels { window.rightPanel = panel }
    }

    /// ⌃⌘S y el botón de la barra superior: pliega o despliega la barra lateral.
    func toggleSidebar() {
        guard windowIsVisible else { return }
        let window = window
        animatePanels { window.sidebarCollapsed.toggle() }
    }

    /// Anima un cambio que mueve los bordes de las terminales (barra lateral, panel de cambios).
    /// Durante la animación las terminales no cambian de tamaño; se ajustan una vez al terminar.
    /// Con *Reducir movimiento* el cambio es inmediato.
    private func animatePanels(_ change: () -> Void) {
        guard let animation = Theme.Motion.allowed(Theme.Motion.panel), window.isOnScreen else {
            change()
            return
        }
        let window = window
        window.sidebarAnimationID &+= 1
        let id = window.sidebarAnimationID
        window.sidebarResizing = true
        // Si entretanto se ha vuelto a pulsar (o se arrastra el borde), la que termina es la otra.
        let finish = {
            guard window.sidebarAnimationID == id else { return }
            window.sidebarResizing = false
        }
        withAnimation(animation, change) {
            finish()
        }
        // Por si la completion de la animación no llega: las terminales no se quedan congeladas.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { finish() }
    }

    /// Estadísticas en la ventana principal, en lugar de las terminales. Con la ventana
    /// cerrada, la vuelve a mostrar.
    func showStats() {
        showWindowIfHidden()
        dismissOverlays()
        window.findOpen = false
        window.rightPanel = .none
        window.statsOpen = true
    }

    /// Vuelve a las terminales.
    func closeStats() {
        window.statsOpen = false
    }

    /// ⌘⇧U y clic en «Hoy N».
    func toggleStats() {
        if window.statsOpen && windowIsVisible { closeStats() } else { showStats() }
    }
}
