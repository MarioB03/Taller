import AppKit
import Foundation
import Observation
import TallerCore

/// Estado global de la app: sesiones, selección, pantalla dividida y conexión con los hooks.
@Observable @MainActor
final class AppModel {
    private(set) var sessions: [SessionModel] = []
    /// Sesión del panel principal. Se cambia solo con `select(_:)`.
    private(set) var selectedID: UUID?
    private(set) var isSplit = false
    private(set) var secondaryID: UUID?
    /// `false` si el canal local de hooks no se pudo abrir o se cerró: sin estado en vivo.
    private(set) var liveStatusAvailable = true
    /// Motivo técnico cuando `liveStatusAvailable` es `false`.
    private(set) var liveStatusIssue: String?

    /// Sesiones en el orden de la barra (`sidebarRows`, ocultas incluidas). De él salen
    /// "Necesitan tu atención", ⌘K y el menú de la barra de menús.
    var orderedSessions: [SessionModel] { SidebarLayout.ordered(sessions, rows: sidebarRows, id: \.id) }

    /// Sesiones en "esperando tu respuesta", en el orden de la barra. Una terminal nunca.
    var attention: [SessionModel] { SessionLayout.partition(orderedSessions) { Self.attentionStatus($0) }.attention }
    /// El resto de sesiones, en el orden de la barra.
    var others: [SessionModel] { SessionLayout.partition(orderedSessions) { Self.attentionStatus($0) }.others }

    /// Estado con el que se reparte entre atención y el resto: el de una terminal nunca cuenta
    /// como espera (además de que `setStatus` no se lo cambia).
    private static func attentionStatus(_ s: SessionModel) -> SessionStatus {
        s.kind.followsClaudeStatus ? s.status : .claudeExited
    }

    var selected: SessionModel? { selectedID.flatMap(session) }
    var secondary: SessionModel? { isSplit ? secondaryID.flatMap(session) : nil }

    func session(_ id: UUID) -> SessionModel? { sessions.first { $0.id == id } }

    // MARK: Barra lateral

    /// Los plegados de antes ("collapsedSidebarGroups") eran claves de repo: se ignoran.
    static let collapsedGroupsKey = "collapsedSidebarHeads"

    /// Grupos plegados en la barra, por el id de su cabeza (`SidebarRow.groupKey`). Se guarda en
    /// `UserDefaults`.
    var collapsedGroups: Set<String> =
        Set(UserDefaults.standard.stringArray(forKey: AppModel.collapsedGroupsKey) ?? []) {
        didSet {
            guard collapsedGroups != oldValue else { return }
            UserDefaults.standard.set(Array(collapsedGroups).sorted(), forKey: AppModel.collapsedGroupsKey)
        }
    }

    /// Sube al cambiar `pinned` o `colorIndex` en el registro (que no se observa), para que la
    /// interfaz que los lee se vuelva a pintar.
    private var registryRevision = 0

    /// Orden de la barra (spec, "Orden visible"): fijadas y luego el resto; las creadas desde otra
    /// sesión, bajo su padre, y los worktrees sin padre, bajo la carpeta principal de su repo.
    /// Incluye ocultas y en espera, en su sitio.
    var sidebarRows: [SidebarRow] {
        _ = registryRevision
        let byID = Dictionary(uniqueKeysWithValues: sessions.map { ($0.id, $0) })
        let entries = registry.records.map {
            SidebarEntry(id: $0.id, pinned: $0.pinned, repoKey: byID[$0.id]?.repoKey,
                         parentID: $0.parentID, isLinkedWorktree: byID[$0.id]?.isLinkedWorktree ?? false)
        }
        return SidebarLayout.rows(entries, collapsed: collapsedGroups)
    }

    /// Pliega o despliega el grupo de la cabeza `key` (su uuidString). Al plegar, si la seleccionada queda oculta pasa a la
    /// cabeza del grupo, y si la secundaria queda oculta se recalcula.
    func toggleGroup(_ key: String) {
        if collapsedGroups.contains(key) {
            collapsedGroups.remove(key)
            return
        }
        collapsedGroups.insert(key)
        let rows = sidebarRows
        if let selectedID, let head = Self.hiddenHead(of: selectedID, in: rows) {
            select(head)
        }
        keepSecondaryVisible()
    }

    func isPinned(_ id: UUID) -> Bool {
        _ = registryRevision
        return registry.records.first { $0.id == id }?.pinned ?? false
    }

    /// Fija la sesión arriba (bloque Fijadas) o la devuelve a Sesiones.
    func setPinned(_ pinned: Bool, for id: UUID) {
        guard let record = registry.records.first(where: { $0.id == id }), record.pinned != pinned else { return }
        registry.update(id: id) { $0.pinned = pinned }
        registryRevision &+= 1
        save()
        sidebarOrderChanged()
    }

    /// Color elegido para el avatar de la sesión; `nil` es el automático.
    func colorIndex(for id: UUID) -> Int? {
        _ = registryRevision
        return registry.records.first { $0.id == id }?.colorIndex
    }

    /// Elige el color del avatar; `nil` (o fuera de rango) vuelve al automático.
    func setColor(_ index: Int?, for id: UUID) {
        let clean = SessionRecord.cleanColor(index)
        guard let record = registry.records.first(where: { $0.id == id }), record.colorIndex != clean else { return }
        registry.update(id: id) { $0.colorIndex = clean }
        registryRevision &+= 1
        save()
    }

    /// Tras cambiar el orden de la barra sin que el usuario elija nada (llega la clave de un repo,
    /// se fija una sesión): la seleccionada nunca queda oculta (se despliega su grupo) y la
    /// secundaria tampoco (se recalcula).
    func sidebarOrderChanged() {
        if let selectedID, let row = sidebarRows.first(where: { $0.id == selectedID }),
           row.isHidden, let key = row.groupKey {
            collapsedGroups.remove(key)
        }
        keepSecondaryVisible()
    }

    /// Si la secundaria está oculta en un grupo plegado, elige otra como al abrir la división.
    private func keepSecondaryVisible() {
        guard isSplit, let secondaryID else { return }
        let numbered = numberedOrder
        guard !numbered.contains(secondaryID) else { return }
        self.secondaryID = SessionLayout.secondary(order: numbered, selected: selectedID, waiting: waitingIDs)
        if let candidate = self.secondaryID {
            launchVisible()
            refreshGit(candidate)
        } else {
            setSplit(false)
        }
    }

    /// Cabeza del grupo de `id` si `id` está oculta en `rows`; `nil` si se ve.
    private static func hiddenHead(of id: UUID, in rows: [SidebarRow]) -> UUID? {
        guard let i = rows.firstIndex(where: { $0.id == id }), rows[i].isHidden else { return nil }
        return rows[..<i].last { !$0.isChild }?.id
    }

    /// Cabeza provisional (spec, "Madre en espera"): si la cabeza real del grupo de `id` espera y
    /// `id` es la primera hija que no espera, la barra la pinta como cabeza; arrastrarla mueve el
    /// grupo como si fuera la madre. Devuelve la cabeza real en ese caso; si no, `id`.
    private func realHead(forDisplayed id: UUID, rows: [SidebarRow], waiting: Set<UUID>) -> UUID {
        guard let i = rows.firstIndex(where: { $0.id == id }), rows[i].isChild,
              let headIndex = rows[..<i].lastIndex(where: { !$0.isChild }),
              waiting.contains(rows[headIndex].id),
              rows[headIndex..<i].allSatisfy({ waiting.contains($0.id) })
        else { return id }
        return rows[headIndex].id
    }

    // MARK: Configuración

    static let gitRefreshInterval: Duration = .seconds(10)

    @ObservationIgnored var registry: SessionRegistry
    @ObservationIgnored private let supportURL: URL
    private var sessionsURL: URL { supportURL.appendingPathComponent("sessions.json") }
    private var settingsURL: URL { supportURL.appendingPathComponent("claude-settings.json") }
    var socketURL: URL { supportURL.appendingPathComponent("taller.sock") }
    @ObservationIgnored var hookServer: HookServer?
    @ObservationIgnored var loops: [Task<Void, Never>] = []
    @ObservationIgnored var defaultsObserver: (any NSObjectProtocol)?
    @ObservationIgnored var optionAsMeta = TerminalSession.optionAsMetaEnabled
    @ObservationIgnored var fontSize = TerminalSession.fontSize
    @ObservationIgnored var scrollbackLines = TerminalSession.scrollbackLines

    /// Uso de Claude Code en el día, para el pie de la barra lateral.
    @ObservationIgnored let dailyUsage = DailyUsageModel()
    /// Todo el uso de Claude Code, para la ventana de Estadísticas. Se lee al abrirla, partiendo
    /// de su caché en Application Support.
    @ObservationIgnored let usageStats: UsageStatsModel

    static let resumeKey = "resumeOnReopen"
    @ObservationIgnored let notifier = Notifier()


    init(supportURL: URL = AppModel.defaultSupportURL()) {
        self.supportURL = supportURL
        usageStats = UsageStatsModel(cacheURL: supportURL.appendingPathComponent(UsageStatsScanner.cacheFileName))
        do {
            try FileManager.default.createDirectory(
                at: supportURL, withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700])
            // Si ya existía, createDirectory no toca sus permisos.
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: supportURL.path)
        } catch {
            AppLog.error("No se pudo crear Application Support: \(error.localizedDescription)", category: "AppModel")
        }

        let hookPath = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/taller-hook").path
        do {
            try ClaudeSettings.writeSessionSettings(hookPath: hookPath, to: supportURL.appendingPathComponent("claude-settings.json"))
        } catch {
            AppLog.error("No se pudo escribir claude-settings.json: \(error.localizedDescription)", category: "AppModel")
        }

        registry = SessionRegistry.load(from: supportURL.appendingPathComponent("sessions.json"))
        let resume = UserDefaults.standard.object(forKey: AppModel.resumeKey) as? Bool ?? true
        sessions = registry.records.map { SessionModel(record: $0, launchMode: resume ? .restore : .fresh) }
        // Una terminal en la misma carpeta no tiene conversación: no cuenta como compartida.
        sharedAtLoad = ProjectFolders.sharedFolderIDs(registry.records.filter { $0.kind == .claude })
        refreshNames()
        sessions.forEach { refreshRepoKey($0.id) }
        notifier.onOpenSession = { [weak self] id in
            AppDelegate.showMainWindow()
            self?.select(id)
        }
        notifier.onAnswerPermission = { [weak self] answer, id, requestID in
            self?.answerPermission(answer, requestID: requestID, in: id)
        }

        startHookServer()
        startLoops()
        observeSettings()
        Theme.applyAppearance()

        if let first = sessions.first {
            select(first.id)
        }
        if registry.isSplit {
            setSplit(true)
        }
    }

    nonisolated static func defaultSupportURL() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("Taller", isDirectory: true)
    }

    // MARK: Acciones

    /// Abre una sesión nueva en la carpeta, aunque ya haya otra en ella, y la apunta en recientes.
    /// `remember == false` (worktrees) no la apunta en recientes. `parent` es la sesión desde la
    /// que se crea (la barra la anida bajo ella); desde la paleta, Finder o recientes no hay.
    /// `kind` dice si lanza Claude Code o solo la shell. Devuelve el id de la sesión.
    @discardableResult
    func openFolder(_ url: URL, kind: SessionKind = .claude, remember: Bool = true, parent: UUID? = nil) -> UUID {
        let record = addRecord(path: url.path, kind: kind, parent: parent)
        sessions.append(SessionModel(record: record, launchMode: .fresh))
        refreshNames()
        refreshRepoKey(record.id)
        if remember {
            // Sin duplicar la misma carpeta escrita de otra forma (symlinks, barra final).
            let target = ProjectFolders.folderKey(record.path)
            recentPaths = ProjectFolders.addingRecent(
                record.path, to: recentPaths.filter { ProjectFolders.folderKey($0) != target })
            UserDefaults.standard.set(recentPaths, forKey: ProjectFolders.recentsKey)
        }
        save()
        select(record.id)
        return record.id
    }

    /// Abre una sesión nueva en `folder` que retoma la conversación (`claude --resume <id>`). Si
    /// ya está abierta en otra sesión, va a esa. No se apunta en recientes: la carpeta ya lo está.
    /// `parent` es la sesión desde la que se retoma (la barra la anida bajo ella).
    @discardableResult
    func openConversation(folder: String, conversationID: String, parent: UUID? = nil) -> UUID? {
        guard ConversationHistory.isSafeID(conversationID) else { return nil }
        if let existing = session(forConversation: conversationID) {
            select(existing)
            return existing
        }
        // Los mismos argumentos de Claude Code que otra sesión de Claude de la carpeta, si la hay.
        let arguments = registry.records(atPath: folder).first { $0.kind == .claude }?.claudeArguments
        var record = addRecord(path: folder, parent: parent)
        registry.update(id: record.id) {
            $0.claudeSessionID = conversationID
            // `.restore` solo lanza Claude Code si estaba abierto; así retoma con `--resume <id>`.
            $0.claudeWasRunning = true
            $0.claudeArguments = arguments
        }
        record.claudeSessionID = conversationID
        record.claudeWasRunning = true
        record.claudeArguments = arguments
        let model = SessionModel(record: record, launchMode: .restore)
        model.requestedConversationID = conversationID
        sessions.append(model)
        refreshNames()
        refreshRepoKey(record.id)
        save()
        select(record.id)
        return record.id
    }

    /// Abre una terminal nueva (sin Claude Code) en la carpeta de la sesión `id`, que es su
    /// worktree si la sesión es de uno, anidada bajo ella y seleccionada. No hereda argumentos de
    /// Claude ni se apunta en recientes: la carpeta ya lo está.
    @discardableResult
    func openTerminal(nextTo id: UUID) -> UUID? {
        guard let origin = session(id), !origin.folderMissing else { return nil }
        return openFolder(URL(fileURLWithPath: origin.record.path, isDirectory: true),
                          kind: .terminal, remember: false, parent: id)
    }

    /// Añade al registro una sesión nueva en `path` con su padre, si lo tiene y sigue abierto.
    private func addRecord(path: String, kind: SessionKind = .claude, parent: UUID?) -> SessionRecord {
        var record = registry.addNew(path: path, kind: kind)
        if let parent, session(parent) != nil {
            registry.update(id: record.id) { $0.parentID = parent }
            record.parentID = parent
        }
        return record
    }

    /// Últimas carpetas abiertas (más reciente primero), aunque se cerrara su sesión.
    private(set) var recentPaths: [String] =
        UserDefaults.standard.stringArray(forKey: ProjectFolders.recentsKey) ?? []

    /// Sesiones abiertas de esa carpeta.
    func sessionCount(atPath path: String) -> Int {
        registry.records(atPath: path).count
    }

    /// Primera sesión de Claude Code abierta de esa carpeta, o la primera de cualquier tipo si
    /// solo hay terminales (para crear un worktree desde ella: así hereda los argumentos de
    /// Claude de la hermana de Claude y no los de una terminal).
    func firstSession(atPath path: String) -> UUID? {
        let records = registry.records(atPath: path)
        return (records.first { $0.kind == .claude } ?? records.first)?.id
    }

    /// Recalcula `· N` en los nombres tras crear, cerrar o mover sesiones.
    private func refreshNames() {
        let names = ProjectFolders.displayNames(registry.records)
        for s in sessions {
            if let name = names[s.id], s.displayName != name { s.displayName = name }
        }
    }

    /// Sesiones que al cargar `sessions.json` compartían carpeta con otra. Se fija al arrancar:
    /// las ocultas se lanzan tarde, y cerrar una hermana antes no debe darle a esta `--continue`
    /// (retomaría la conversación de la cerrada).
    @ObservationIgnored private var sharedAtLoad: Set<UUID> = []

    /// Sin id guardado, `--continue` solo si ninguna otra sesión de Claude Code comparte (ni
    /// compartía al arrancar) la carpeta. Las terminales no cuentan: no tienen conversación.
    private func allowsContinue(_ record: SessionRecord) -> Bool {
        !sharedAtLoad.contains(record.id)
            && registry.records(atPath: record.path).filter { $0.kind == .claude }.count <= 1
    }

    func select(_ id: UUID) {
        guard session(id) != nil else { return }
        // Ir a una hija oculta (⌘K, aviso, ⌘⇧A…) despliega su grupo.
        if let row = sidebarRows.first(where: { $0.id == id }), row.isHidden, let key = row.groupKey {
            collapsedGroups.remove(key)
        }
        let previous = selectedID
        selectedID = id
        if isSplit {
            secondaryID = SessionLayout.secondaryAfterSelecting(
                id, previousSelected: previous, currentSecondary: secondaryID,
                order: numberedOrder, waiting: waitingIDs
            )
            if secondaryID == nil { setSplit(false) }
        }
        launchVisible()
        refreshGit(id)
    }

    /// Abre o cierra la pantalla dividida. Al abrir, la secundaria es la primera sesión
    /// en espera distinta de la seleccionada o, si no hay, la siguiente en orden.
    func toggleSplit() {
        setSplit(!isSplit)
    }

    /// Quita un panel de la pantalla dividida (× de su cabecera); la sesión sigue abierta. Si se
    /// quita el principal, la secundaria pasa a ser la seleccionada.
    func closePane(_ pane: WindowState.Pane) {
        guard isSplit else { return }
        if pane == .primary, let secondaryID, session(secondaryID) != nil {
            selectedID = secondaryID
            refreshGit(secondaryID)
        }
        isSplit = false
        secondaryID = nil
        registry.isSplit = false
        save()
    }

    /// Pantalla dividida que propone soltar `dragged` en la mitad `side` de la zona de
    /// terminales (`nil` si no hay con qué dividir). Ver `SessionLayout.splitDrop`.
    func splitDrop(_ dragged: UUID, side: PaneSide) -> (primary: UUID, secondary: UUID)? {
        guard session(dragged) != nil else { return nil }
        return SessionLayout.splitDrop(
            dragged: dragged, side: side, selected: selectedID, secondary: secondaryID,
            isSplit: isSplit, order: numberedOrder, waiting: waitingIDs
        )
    }

    /// Pone `primary` a la izquierda y `secondary` a la derecha en pantalla dividida. Devuelve
    /// `false` (y no cambia nada) si son la misma o alguna ya no existe.
    @discardableResult
    func applySplit(primary: UUID, secondary: UUID) -> Bool {
        guard primary != secondary, session(primary) != nil, session(secondary) != nil else { return false }
        // Ir a una hija oculta despliega su grupo, como `select(_:)`.
        for id in [primary, secondary] {
            if let row = sidebarRows.first(where: { $0.id == id }), row.isHidden, let key = row.groupKey {
                collapsedGroups.remove(key)
            }
        }
        selectedID = primary
        secondaryID = secondary
        isSplit = true
        registry.isSplit = true
        launchVisible()
        refreshGit(primary)
        refreshGit(secondary)
        save()
        return true
    }

    /// `true` si cerrar la sesión requiere confirmación (está trabajando). La interfaz
    /// muestra la alerta y, si el usuario acepta, llama a `close(_:)`.
    func requestClose(_ id: UUID) -> Bool {
        guard let s = session(id) else { return false }
        return SessionLayout.closeNeedsConfirmation(s.status)
    }

    /// Termina la terminal, quita la sesión y persiste. No pide confirmación: ver `requestClose(_:)`.
    func close(_ id: UUID) {
        guard let s = session(id) else { return }
        // Si la que se cierra está a la vista, el orden sin ocultas (la nueva seleccionada se verá);
        // si es una hija oculta, el orden completo, que sí la contiene.
        let previousOrder = numberedOrder.contains(id) ? numberedOrder : order
        s.terminal?.onProcessExit = nil
        s.terminal?.onKeypress = nil
        s.terminal?.terminate()
        s.auxTerminal?.onProcessExit = nil
        s.auxTerminal?.terminate()
        sessions.removeAll { $0.id == id }
        registry.remove(id: id)
        // Sus hijas se quedan sueltas: el plegado que llevaba su id ya no sirve.
        collapsedGroups.remove(id.uuidString)
        refreshNames()

        selectedID = SessionLayout.selectionAfterRemoving(id, from: previousOrder, selected: selectedID)
        if isSplit {
            if secondaryID == id || secondaryID == selectedID {
                secondaryID = SessionLayout.secondary(order: numberedOrder, selected: selectedID, waiting: waitingIDs)
            }
            if secondaryID == nil { isSplit = false; registry.isSplit = false }
        }
        // Al quitar la cabeza de un grupo plegado, la nueva puede dejar a otra a la vista u oculta.
        sidebarOrderChanged()
        save()
        launchVisible()
        if let selectedID { refreshGit(selectedID) }
        updateDockBadge()
    }

    /// Arrastrar en la barra lateral (spec, "Arrastrar"): una cabeza o una suelta mueve su grupo
    /// entero dentro del bloque; una hija se reordena dentro de su grupo. Cambia el registro (y
    /// con él el orden de la barra y los atajos ⌘1…⌘9). Devuelve `true` si ha movido algo.
    @discardableResult
    func move(_ moving: UUID, onto target: UUID) -> Bool {
        let rows = sidebarRows
        let (movingID, targetID) = dropIDs(moving: moving, onto: target, rows: rows, waiting: waitingIDs)
        guard let ids = SidebarLayout.reorder(moving: movingID, onto: targetID, rows: rows),
              ids != registry.records.map(\.id) else { return false }
        registry.reorder(to: ids)
        let byID = Dictionary(uniqueKeysWithValues: sessions.map { ($0.id, $0) })
        sessions = registry.records.compactMap { byID[$0.id] }
        refreshNames()
        save()
        return true
    }

    /// Línea de inserción que se ve al pasar `moving` sobre `target` en la barra: la misma
    /// resolución de ids que `move`, así que hay línea exactamente cuando soltar movería algo.
    /// Si la fila junto a la que iría no se pinta (espera arriba), la línea pasa a la fila pintada
    /// más cercana de su grupo: la primera desde ella hacia abajo si es el borde superior, la
    /// última del grupo si es el inferior. `nil` si no queda ninguna.
    func insertionMarker(moving: UUID, onto target: UUID) -> InsertionMarker? {
        let rows = sidebarRows
        let waiting = waitingIDs
        let (movingID, targetID) = dropIDs(moving: moving, onto: target, rows: rows, waiting: waiting)
        guard let marker = SidebarLayout.insertionMarker(moving: movingID, onto: targetID, rows: rows),
              let index = rows.firstIndex(where: { $0.id == marker.anchor })
        else { return nil }
        let painted = Set(SidebarLayout.displayRows(rows, block: rows[index].block, waiting: waiting).map(\.id))
        if painted.contains(marker.anchor) { return marker }
        // Grupo de la fila: desde su cabeza hasta la última hija contigua.
        let head = rows[...index].lastIndex { !$0.isChild } ?? index
        var end = head
        while end + 1 < rows.count, rows[end + 1].isChild, rows[end + 1].block == rows[head].block,
              rows[end + 1].groupKey == rows[head].groupKey {
            end += 1
        }
        let group = rows[head...end]
        let anchor: SidebarRow? = switch marker.edge {
        case .top: group[index...].first { painted.contains($0.id) }
        case .bottom: group.last { painted.contains($0.id) }
        }
        return anchor.map { InsertionMarker(anchor: $0.id, edge: marker.edge) }
    }

    /// Ids que usa el modelo al soltar `moving` (fila pintada) sobre `target`.
    private func dropIDs(moving: UUID, onto target: UUID, rows: [SidebarRow],
                         waiting: Set<UUID>) -> (moving: UUID, target: UUID) {
        // La cabeza provisional de un grupo con la madre en espera arrastra como la madre.
        let movingID = realHead(forDisplayed: moving, rows: rows, waiting: waiting)
        let movesGroup = rows.first { $0.id == movingID }.map { !$0.isChild } ?? false
        // Al mover un grupo da igual qué fila del destino; una hija, en cambio, se suelta sobre
        // la fila concreta que se ve (también si es la cabeza provisional de su propio grupo).
        let targetID = movesGroup ? realHead(forDisplayed: target, rows: rows, waiting: waiting) : target
        return (movingID, targetID)
    }

    /// Argumentos extra de `claude` para el repo de la sesión.
    func claudeArguments(for id: UUID) -> String? {
        registry.records.first { $0.id == id }?.claudeArguments
    }

    /// Guarda los argumentos extra. Se usan la próxima vez que se lance Claude Code en la sesión
    /// (al reabrirla, con "Abrir Claude Code" o al volver a abrir Taller); no reinicia nada.
    func setClaudeArguments(_ raw: String, for id: UUID) {
        // Una terminal no lanza Claude Code: no tiene argumentos.
        guard SessionRecord.argumentsProblem(raw) == nil,
              registry.records.first(where: { $0.id == id })?.kind == .claude else { return }
        let clean = SessionRecord.cleanArguments(raw)
        guard registry.records.first(where: { $0.id == id })?.claudeArguments != clean else { return }
        registry.update(id: id) { $0.claudeArguments = clean }
        save()
    }

    /// Nombre propio de la sesión; `nil` si usa el de la carpeta.
    func customName(for id: UUID) -> String? {
        registry.records.first { $0.id == id }?.customName
    }

    /// Da a la sesión un nombre propio en la barra lateral, los menús y los avisos. Vacío lo
    /// quita y vuelve el de la carpeta (con su ` · N` si toca).
    func setCustomName(_ raw: String, for id: UUID) {
        let clean = SessionRecord.cleanName(raw)
        guard registry.records.first(where: { $0.id == id })?.customName != clean else { return }
        registry.update(id: id) { $0.customName = clean }
        refreshNames()
        save()
    }

    /// ⌘⇧A: la siguiente sesión que espera respuesta tras `current`, dando la vuelta.
    func nextWaiting(after current: UUID?) -> UUID? {
        SessionLayout.nextWaiting(after: current, order: order, waiting: waitingIDs)
    }

    /// Título de la acción de dividir; `nil` si no hay con qué dividir.
    var splitActionTitle: String? {
        SessionText.splitActionTitle(isSplit: isSplit, sessionCount: sessions.count)
    }

    /// Número ⌘1…⌘9 en el orden de la barra; las hijas de grupos plegados no llevan.
    func shortcutNumber(for id: UUID) -> Int? {
        guard let i = numberedOrder.firstIndex(of: id), i < 9 else { return nil }
        return i + 1
    }

    /// Lanza la terminal de la sesión si aún no está lanzada. Si la carpeta ya no existe no
    /// lanza nada ni toca el registro: marca `folderMissing` y la interfaz lo explica.
    func launchIfNeeded(_ id: UUID) {
        guard let s = session(id), s.terminal == nil,
              let record = registry.records.first(where: { $0.id == id }) else { return }
        var isDirectory: ObjCBool = false
        let exists = FileManager.default.fileExists(atPath: record.path, isDirectory: &isDirectory)
        s.folderMissing = !(exists && isDirectory.boolValue)
        guard !s.folderMissing else { return }
        let command = LaunchCommand.make(record: record, mode: s.launchMode, settingsPath: settingsURL.path,
                                         allowContinue: allowsContinue(record))
        let terminal = TerminalSession(
            record: record,
            command: command,
            extraEnv: ["TALLER_SOCKET": socketURL.path]
        )
        terminal.onKeypress = { [weak self, weak s] in
            guard let s else { return }
            // Un aviso de permiso que llegue después puede ser de un diálogo ya contestado.
            s.answeredSinceToolStart = true
            self?.setStatus(s, s.status.keypress(now: Date()))
        }
        terminal.onProcessExit = { [weak self] in
            self?.claudeExited(id)
        }
        s.terminal = terminal
        // A propósito sin `setStatus`: es un reinicio por lanzamiento, no un evento, y no avisa.
        s.waitingSince = nil
        s.status = SessionLayout.statusAfterLaunch(
            launchesClaude: LaunchCommand.launchesClaude(record: record, mode: s.launchMode),
            now: Date()
        )
        terminal.start()
    }

    /// Vuelve a abrir una sesión cuya shell ha terminado, en modo `.restore`. Crea una
    /// `TerminalSession` nueva: el PTY anterior ya no existe.
    func relaunch(_ id: UUID) {
        guard let s = session(id), s.shellExited else { return }
        if let old = s.terminal {
            old.onProcessExit = nil
            old.onKeypress = nil
            old.terminate()
        }
        s.terminal = nil
        s.shellExited = false
        s.launchMode = .restore
        // Al terminar la shell se marcó `claudeWasRunning = false`; para que `.restore`
        // retome la conversación (`--resume <id>` o `--continue`) y no abra solo la shell.
        // Una terminal solo vuelve a abrir su shell.
        if s.kind == .claude { setClaudeWasRunning(true, id: id) }
        launchIfNeeded(id)
    }

    /// Claude Code se ha cerrado pero la shell sigue viva: escribe en ella la orden que
    /// retoma la conversación con `--settings`, para volver a tener estado en vivo.
    func openClaude(_ id: UUID) {
        guard let s = session(id), s.kind == .claude, s.status == .claudeExited, !s.shellExited,
              let terminal = s.terminal,
              let record = registry.records.first(where: { $0.id == id }) else { return }
        // Ctrl-U borra lo que hubiera a medio escribir en la línea antes de la orden.
        terminal.send(text: "\u{15}" + LaunchCommand.claudeOnly(record: record, settingsPath: settingsURL.path,
                                                                   allowContinue: allowsContinue(record)) + "\r")
    }

    /// Alguna sesión está trabajando o esperando respuesta.
    var hasActiveSessions: Bool {
        sessions.contains { s in
            switch s.status {
            case .working, .waiting: true
            default: false
            }
        }
    }

    /// Al salir de la app: termina todas las terminales sin tocar `claudeWasRunning` (para
    /// que la próxima apertura retome lo que estaba abierto) y guarda el registro.
    ///
    /// `HookServer.stop()` puede bloquear y no debe ir en el hilo principal; al salir no se
    /// llama: el proceso termina igualmente y el siguiente arranque borra el socket viejo.
    func prepareForTermination() {
        loops.forEach { $0.cancel() }
        loops = []
        if let defaultsObserver {
            NotificationCenter.default.removeObserver(defaultsObserver)
            self.defaultsObserver = nil
        }
        let terminals = sessions.compactMap(\.terminal) + sessions.compactMap(\.auxTerminal)
        for terminal in terminals {
            terminal.onProcessExit = nil
            terminal.onKeypress = nil
        }
        // Bloquea como mucho `TerminalSession.exitGracePeriod`: la app sale enseguida y el
        // remate asíncrono de `terminate()` no llegaría a ejecutarse.
        TerminalSession.terminateAllAndWait(terminals)
        save()
    }

    // MARK: Hooks

    func liveStatusLost(_ reason: String) {
        AppLog.error("Sin estado en vivo: \(reason)", category: "AppModel")
        liveStatusAvailable = false
        liveStatusIssue = reason
    }

    // MARK: Utilidades

    /// Orden de la barra completo, ocultas incluidas: para ⌘⇧A (que despliega al llegar).
    private var order: [UUID] { sidebarRows.map(\.id) }

    /// Orden de la barra sin las hijas de grupos plegados: el de ⌘1…⌘9 y el del panel
    /// secundario (una hija oculta nunca va a la derecha).
    private var numberedOrder: [UUID] { SidebarLayout.numbered(sidebarRows) }

    private var waitingIDs: Set<UUID> { Set(attention.map(\.id)) }

    /// Sesiones visibles: la seleccionada y, en pantalla dividida, la secundaria.
    var visibleIDs: [UUID] {
        [selectedID, isSplit ? secondaryID : nil].compactMap { $0 }
    }

    private func launchVisible() {
        visibleIDs.forEach(launchIfNeeded)
    }

    private func setSplit(_ on: Bool) {
        if on, let candidate = SessionLayout.secondary(order: numberedOrder, selected: selectedID, waiting: waitingIDs) {
            secondaryID = candidate
            isSplit = true
            launchVisible()
            refreshGit(candidate)
        } else {
            // Apagar, o no hay otra sesión para el panel secundario.
            isSplit = false
            secondaryID = nil
        }
        if registry.isSplit != isSplit {
            registry.isSplit = isSplit
            save()
        }
    }

    func save() {
        do {
            try registry.save(to: sessionsURL)
        } catch {
            AppLog.error("No se pudo guardar sessions.json: \(error.localizedDescription)", category: "AppModel")
        }
    }
}
