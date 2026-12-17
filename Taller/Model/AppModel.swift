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
    /// Ficheros que ha editado Claude Code en cada sesión, para marcar choques entre sesiones.
    var fileClaims = FileClaims()

    /// Sesiones en el orden de la barra (`projectSections`, plegadas incluidas) y, al final, las
    /// que aún esperan su clave de proyecto. De él salen "Necesitan tu atención", ⌘K y el menú
    /// de la barra de menús.
    var orderedSessions: [SessionModel] {
        let byID = Dictionary(uniqueKeysWithValues: sessions.map { ($0.id, $0) })
        return ProjectLayout.order(projectSections).compactMap { byID[$0] }
            + sessions.filter(\.awaitingProjectKey)
    }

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

    static let pinnedProjectsKey = "pinnedProjects"
    static let collapsedProjectsKey = "collapsedProjects"
    static let projectColorsKey = "projectColors"
    /// Ya se pasaron los fijados y colores de sesión (registro) a proyecto (`UserDefaults`).
    static let projectsMigratedKey = "projectsMigrated"
    /// Lo que se espera a git para saber el proyecto de una sesión antes de colocarla por ruta.
    static let projectKeyLimit: Duration = .milliseconds(500)

    /// Proyectos fijados (claves). Van primero en la barra. Se guarda en `UserDefaults`.
    private(set) var pinnedProjects: Set<String> =
        Set(UserDefaults.standard.stringArray(forKey: AppModel.pinnedProjectsKey) ?? []) {
        didSet {
            guard pinnedProjects != oldValue else { return }
            UserDefaults.standard.set(Array(pinnedProjects).sorted(), forKey: AppModel.pinnedProjectsKey)
        }
    }

    /// Proyectos plegados (claves). Se guarda en `UserDefaults`.
    private(set) var collapsedProjects: Set<String> =
        Set(UserDefaults.standard.stringArray(forKey: AppModel.collapsedProjectsKey) ?? []) {
        didSet {
            guard collapsedProjects != oldValue else { return }
            UserDefaults.standard.set(Array(collapsedProjects).sorted(), forKey: AppModel.collapsedProjectsKey)
        }
    }

    /// Color elegido del avatar de cada proyecto (clave → índice de la paleta). Sin entrada, el
    /// automático. Se guarda en `UserDefaults`.
    private(set) var projectColors: [String: Int] =
        UserDefaults.standard.dictionary(forKey: AppModel.projectColorsKey) as? [String: Int] ?? [:] {
        didSet {
            guard projectColors != oldValue else { return }
            UserDefaults.standard.set(projectColors, forKey: AppModel.projectColorsKey)
        }
    }

    /// `true` mientras se resuelven las claves de proyecto de los registros que no la tenían al
    /// arrancar (como mucho `projectKeyLimit`). La barra espera a ella para no recolocar nada.
    private(set) var projectKeysPending = false

    /// Sube al cambiar `projectKey` o la ruta en el registro (que no se observa), para que la
    /// interfaz que lo lee se vuelva a pintar.
    var registryRevision = 0

    /// Proyectos de la barra (spec §2): fijados primero y luego el resto, cada uno con todas sus
    /// sesiones (plegadas y en espera incluidas). Sin las que aún esperan su clave.
    var projectSections: [ProjectSection] {
        _ = registryRevision
        let byID = Dictionary(uniqueKeysWithValues: sessions.map { ($0.id, $0) })
        let entries = registry.records.compactMap { record -> ProjectEntry? in
            guard let s = byID[record.id], !s.awaitingProjectKey else { return nil }
            return ProjectEntry(id: record.id, projectKey: Self.projectKey(of: record),
                                rank: ProjectLayout.rank(s.status, kind: s.kind))
        }
        return ProjectLayout.sections(entries, pinned: pinnedProjects, collapsed: collapsedProjects)
    }

    /// Clave guardada del registro o, sin ella, la de su carpeta.
    private static func projectKey(of record: SessionRecord) -> String {
        record.projectKey ?? ProjectIdentity.key(path: record.path, commonDir: nil)
    }

    /// Clave del proyecto de la sesión (la de su carpeta si no se conoce otra).
    func projectKey(for id: UUID) -> String {
        _ = registryRevision
        guard let record = registry.records.first(where: { $0.id == id }) else { return "" }
        return Self.projectKey(of: record)
    }

    /// Nombre legible del proyecto de la sesión.
    func projectName(for id: UUID) -> String {
        ProjectIdentity.name(key: projectKey(for: id))
    }

    func isProjectPinned(_ key: String) -> Bool { pinnedProjects.contains(key) }

    /// Fija el proyecto (va primero en la barra) o lo devuelve al resto.
    func setProjectPinned(_ pinned: Bool, key: String) {
        if pinned { pinnedProjects.insert(key) } else { pinnedProjects.remove(key) }
        sidebarOrderChanged()
    }

    func isProjectCollapsed(_ key: String) -> Bool { collapsedProjects.contains(key) }

    /// Pliega o despliega el proyecto. No mueve la selección ni la secundaria (spec, "Plegar con
    /// la seleccionada dentro"): siguen a la vista y la cabecera lo indica.
    func toggleProject(_ key: String) {
        if collapsedProjects.contains(key) { collapsedProjects.remove(key) } else { collapsedProjects.insert(key) }
    }

    /// Color elegido para el avatar del proyecto; `nil` es el automático.
    func projectColor(_ key: String) -> Int? { projectColors[key] }

    /// Elige el color del avatar del proyecto; `nil` (o fuera de rango) vuelve al automático.
    func setProjectColor(_ index: Int?, key: String) {
        projectColors[key] = SessionRecord.cleanColor(index)
    }

    /// Color del avatar de la sesión: el de su proyecto.
    func colorIndex(for id: UUID) -> Int? { projectColor(projectKey(for: id)) }

    /// Títulos de fila de todas las sesiones (spec §5): nombre propio, rama o carpeta, con " · 2"
    /// si se repite dentro del proyecto. La barra lo calcula una vez por pintado y se lo pasa a
    /// las filas, en vez de recorrer el registro en cada una.
    var rowTitles: [UUID: String] {
        _ = registryRevision
        let byID = Dictionary(uniqueKeysWithValues: sessions.map { ($0.id, $0) })
        let items = registry.records.map { record in
            (id: record.id, projectKey: Self.projectKey(of: record), customName: record.customName,
             branch: byID[record.id]?.git?.branch, folder: (record.path as NSString).lastPathComponent)
        }
        return ProjectLayout.rowTitles(items)
    }

    /// Lo que la barra lateral necesita para pintarse, calculado en una sola pasada. Cada
    /// `attention`, `shortcutNumber` o `mainSession` vuelve a calcular las secciones de proyecto
    /// recorriendo el registro: llamados por fila y por cabecera eran decenas de pasadas por pintado.
    struct SidebarSnapshot {
        var sections: [ProjectSection]
        var attention: [SessionModel]
        var waiting: Set<UUID>
        var titles: [UUID: String]
        /// Número de ⌘1…⌘9 de cada sesión que lo lleva.
        var shortcuts: [UUID: Int]
        /// Carpeta principal de cada proyecto (`mainSession(inProject:)`), por clave.
        var mainSessions: [String: UUID]
    }

    var sidebarSnapshot: SidebarSnapshot {
        let sections = projectSections
        let byID = Dictionary(uniqueKeysWithValues: sessions.map { ($0.id, $0) })
        let ordered = ProjectLayout.order(sections).compactMap { byID[$0] } + sessions.filter(\.awaitingProjectKey)
        let attention = SessionLayout.partition(ordered) { Self.attentionStatus($0) }.attention
        let waiting = Set(attention.map(\.id))
        let numbered = ProjectLayout.numbered(sections, waiting: waiting)
        var shortcuts: [UUID: Int] = [:]
        for (i, id) in numbered.prefix(9).enumerated() { shortcuts[id] = i + 1 }
        var mainSessions: [String: UUID] = [:]
        for section in sections {
            if let main = mainSession(among: section.sessions) { mainSessions[section.key] = main }
        }
        return SidebarSnapshot(sections: sections, attention: attention, waiting: waiting, titles: rowTitles,
                               shortcuts: shortcuts, mainSessions: mainSessions)
    }

    /// Título de la fila de una sesión. Para una sola; para pintar varias, `rowTitles`.
    func rowTitle(for id: UUID) -> String {
        rowTitles[id] ?? session(id)?.displayName ?? ""
    }

    /// Tras cambiar el orden de la barra sin que el usuario elija nada (llega la clave de un
    /// proyecto, se fija uno): la secundaria sigue siendo válida (si no, se recalcula).
    func sidebarOrderChanged() {
        keepSecondaryVisible()
    }

    /// Si la secundaria ya no existe o coincide con la seleccionada, elige otra como al abrir la
    /// división. Que su proyecto esté plegado no la saca del panel (spec §3).
    private func keepSecondaryVisible() {
        guard isSplit, let secondaryID, session(secondaryID) == nil || secondaryID == selectedID else { return }
        self.secondaryID = secondaryCandidate()
        if let candidate = self.secondaryID {
            revealProject(of: candidate)
            launchVisible()
            refreshGit(candidate)
        } else {
            setSplit(false)
        }
    }

    /// Ir a una sesión de un proyecto plegado lo despliega, salvo que espere respuesta (ya se ve
    /// arriba, en "Necesitan tu atención").
    private func revealProject(of id: UUID) {
        guard !waitingIDs.contains(id), session(id)?.awaitingProjectKey == false else { return }
        let key = projectKey(for: id)
        if collapsedProjects.contains(key) { collapsedProjects.remove(key) }
    }

    /// Guarda la clave de proyecto de la sesión y la saca de la espera. Si cambia, la barra se
    /// recoloca; si la sesión está a la vista y su nuevo proyecto está plegado, se despliega.
    func setProjectKey(_ key: String, for id: UUID) {
        guard let s = session(id), let record = registry.records.first(where: { $0.id == id }) else { return }
        let wasAwaiting = s.awaitingProjectKey
        guard wasAwaiting || record.projectKey != key else { return }
        if wasAwaiting { s.awaitingProjectKey = false }
        if record.projectKey != key {
            registry.update(id: id) { $0.projectKey = key }
            save()
        }
        registryRevision &+= 1
        if visibleIDs.contains(id) { revealProject(of: id) }
        sidebarOrderChanged()
    }

    /// Una sola vez, pasa a proyecto los fijados y colores que antes eran de sesión (spec §3–§4).
    /// Se llama cuando git ha contestado por todas las sesiones del arranque (clave de repo, o de
    /// ruta si no es repo o falla), no al vencer el límite: con una clave de ruta provisional el
    /// fijado o el color quedarían en una clave huérfana al llegar la de repo.
    private func migrateProjectsIfNeeded() {
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: Self.projectsMigratedKey) else { return }
        let records = registry.records
        pinnedProjects.formUnion(ProjectLayout.migratedPins(records, key: Self.projectKey(of:)))
        projectColors.merge(ProjectLayout.migratedColors(records, key: Self.projectKey(of:))) { current, _ in current }
        defaults.set(true, forKey: Self.projectsMigratedKey)
    }

    /// Sesiones del proyecto, en orden de registro (también las que esperan respuesta).
    private func sessionIDs(inProject key: String) -> [UUID] {
        projectSections.first { $0.key == key }?.sessions ?? []
    }

    /// Carpeta principal del proyecto: la primera sesión que no es un worktree enlazado o, si
    /// todas lo son, la primera. Desde ella se abren sesiones y worktrees nuevos del proyecto.
    func mainSession(inProject key: String) -> UUID? {
        mainSession(among: sessionIDs(inProject: key))
    }

    private func mainSession(among ids: [UUID]) -> UUID? {
        let linked: (UUID) -> Bool = { id in
            guard let s = self.session(id) else { return false }
            return s.isLinkedWorktree || s.git?.isLinkedWorktree == true
        }
        return ids.first { !linked($0) } ?? ids.first
    }

    /// Abre una sesión nueva de `kind` en la carpeta principal del proyecto.
    func newSession(inProject key: String, kind: SessionKind) {
        guard let id = mainSession(inProject: key), let s = session(id) else { return }
        openFolder(URL(fileURLWithPath: s.record.path, isDirectory: true), kind: kind, remember: false)
    }

    /// `true` si cerrar el proyecto requiere confirmación (alguna de sus sesiones trabaja).
    func closeProjectNeedsConfirmation(_ key: String) -> Bool {
        sessionIDs(inProject: key).contains { requestClose($0) }
    }

    /// Cierra todas las sesiones del proyecto. No pide confirmación: ver
    /// `closeProjectNeedsConfirmation(_:)`.
    func closeProject(_ key: String) {
        sessionIDs(inProject: key).forEach(close)
    }

    // MARK: Configuración

    static let gitRefreshInterval: Duration = .seconds(10)

    @ObservationIgnored var registry: SessionRegistry
    @ObservationIgnored private let supportURL: URL
    private var sessionsURL: URL { supportURL.appendingPathComponent("sessions.json") }
    private var settingsURL: URL { supportURL.appendingPathComponent("claude-settings.json") }
    var socketURL: URL { supportURL.appendingPathComponent("taller.sock") }
    /// `ZDOTDIR` de las terminales con zsh (ver `ShellIntegration`).
    private var zshURL: URL { supportURL.appendingPathComponent("zsh", isDirectory: true) }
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
            // Solo lectura de ~/.claude: el padding y el intervalo de la statusline del usuario.
            let userStatusLine = StatusLineRelay.config(
                settings: try? Data(contentsOf: CompactWindow.userSettingsURL))
            try ClaudeSettings.writeSessionSettings(hookPath: hookPath, userStatusLine: userStatusLine,
                                                    to: supportURL.appendingPathComponent("claude-settings.json"))
        } catch {
            AppLog.error("No se pudo escribir claude-settings.json: \(error.localizedDescription)", category: "AppModel")
        }
        do {
            // Para que un `claude` escrito a mano en la terminal también mande los hooks.
            try ShellIntegration.install(in: supportURL.appendingPathComponent("zsh", isDirectory: true))
        } catch {
            AppLog.error("No se pudo escribir la integración con zsh: \(error.localizedDescription)", category: "AppModel")
        }

        registry = SessionRegistry.load(from: supportURL.appendingPathComponent("sessions.json"))
        let resume = UserDefaults.standard.object(forKey: AppModel.resumeKey) as? Bool ?? true
        sessions = registry.records.map { SessionModel(record: $0, launchMode: resume ? .restore : .fresh) }
        // Una terminal en la misma carpeta no tiene conversación: no cuenta como compartida.
        sharedAtLoad = ProjectFolders.sharedFolderIDs(registry.records.filter { $0.kind == .claude })
        refreshNames()
        // Las que traen clave se pintan ya en su proyecto y se comprueban con git; las que no, se
        // resuelven todas a la vez antes de pintar la barra (spec §1).
        let unkeyed = sessions.filter { $0.record.projectKey == nil }
        unkeyed.forEach { $0.awaitingProjectKey = true }
        sessions.filter { $0.record.projectKey != nil }.forEach { refreshRepoKey($0.id) }
        if unkeyed.isEmpty {
            migrateProjectsIfNeeded()
        } else {
            projectKeysPending = true
            resolveProjectKeys(unkeyed.map(\.id),
                               settled: { [weak self] in self?.projectKeysPending = false },
                               resolved: { [weak self] in self?.migrateProjectsIfNeeded() })
        }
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
        appendSession(SessionModel(record: record, launchMode: .fresh))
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
        appendSession(model)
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

    /// Añade al registro una sesión nueva en `path` con su padre, si lo tiene y sigue abierto. El
    /// padre se guarda, pero la barra ya no lo usa (agrupa por proyecto).
    private func addRecord(path: String, kind: SessionKind = .claude, parent: UUID?) -> SessionRecord {
        var record = registry.addNew(path: path, kind: kind)
        if let parent, session(parent) != nil {
            registry.update(id: record.id) { $0.parentID = parent }
            record.parentID = parent
        }
        return record
    }

    /// Pone a la vista la sesión recién creada: en espera de su clave de proyecto, que se pide a
    /// git con el mismo límite que al arrancar (así un worktree nuevo sale ya bajo su repo).
    private func appendSession(_ model: SessionModel) {
        model.awaitingProjectKey = true
        sessions.append(model)
        refreshNames()
        resolveProjectKeys([model.id])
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
    func refreshNames() {
        let names = ProjectFolders.displayNames(registry.records)
        for s in sessions {
            if let name = names[s.id], s.displayName != name { s.displayName = name }
        }
    }

    /// Sesiones que al cargar `sessions.json` compartían carpeta con otra. Se fija al arrancar:
    /// las ocultas se lanzan tarde, y cerrar una hermana antes no debe darle a esta `--continue`
    /// (retomaría la conversación de la cerrada).
    @ObservationIgnored private var sharedAtLoad: Set<UUID> = []

    /// Lo último que se escribió en `sessions.json`: guardar sin cambios no escribe, y el `.bak`
    /// sale de aquí en vez de releer y decodificar el fichero.
    @ObservationIgnored private var lastSavedRegistry: Data?

    /// Sin id guardado, `--continue` solo si ninguna otra sesión de Claude Code comparte (ni
    /// compartía al arrancar) la carpeta. Las terminales no cuentan: no tienen conversación.
    private func allowsContinue(_ record: SessionRecord) -> Bool {
        !sharedAtLoad.contains(record.id)
            && registry.records(atPath: record.path).filter { $0.kind == .claude }.count <= 1
    }

    func select(_ id: UUID) {
        guard session(id) != nil else { return }
        // Ir a una sesión de un proyecto plegado (⌘K, aviso, ⌘⇧A…) lo despliega.
        revealProject(of: id)
        // Ya se está viendo: su aviso de espera o de fin sobra en el Centro de notificaciones.
        notifier.withdrawNotice(for: id)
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
        // Ir a una sesión de un proyecto plegado lo despliega, como `select(_:)`.
        [primary, secondary].forEach(revealProject)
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
        // El orden en el que se busca la vecina que pasa a seleccionada: el numerado (sin las
        // ocultas por el plegado) si la cerrada está a la vista; si no, el completo, que la contiene.
        // La nueva selección puede ser una sesión oculta de un proyecto plegado (spec §3): se
        // permite y la cabecera del proyecto la marca como seleccionada.
        let previousOrder = numberedOrder.contains(id) ? numberedOrder : order
        // Sus avisos ya no llevan a ningún sitio: los botones de un permiso no harían nada.
        setPendingPermission(s, nil)
        notifier.withdrawNotice(for: id)
        fileClaims.release(id)
        s.terminal?.onProcessExit = nil
        s.terminal?.onKeypress = nil
        s.terminal?.onDirectoryChange = nil
        s.terminal?.terminate()
        s.auxTerminal?.onProcessExit = nil
        s.auxTerminal?.terminate()
        sessions.removeAll { $0.id == id }
        registry.remove(id: id)
        refreshNames()

        selectedID = SessionLayout.selectionAfterRemoving(id, from: previousOrder, selected: selectedID)
        if isSplit {
            if secondaryID == id || secondaryID == selectedID {
                secondaryID = secondaryCandidate()
                if let secondaryID { revealProject(of: secondaryID) }
            }
            if secondaryID == nil { isSplit = false; registry.isSplit = false }
        }
        sidebarOrderChanged()
        save()
        launchVisible()
        if let selectedID { refreshGit(selectedID) }
        updateDockBadge()
    }

    /// Arrastrar una sesión en la barra lateral (spec §5): solo se reordena dentro de su proyecto.
    /// Cambia el registro (y con él el orden de la barra y los atajos ⌘1…⌘9). Devuelve `true` si
    /// ha movido algo.
    @discardableResult
    func move(_ moving: UUID, onto target: UUID) -> Bool {
        guard let ids = ProjectLayout.moveSession(moving, onto: target, sections: projectSections) else { return false }
        return reorderRegistry(sectionOrder: ids)
    }

    /// Línea de inserción que se ve al pasar `moving` sobre `target` en la barra: hay línea
    /// exactamente cuando soltar movería algo.
    func insertionMarker(moving: UUID, onto target: UUID) -> InsertionMarker? {
        ProjectLayout.sessionMarker(moving: moving, onto: target, sections: projectSections)
    }

    /// Arrastrar la cabecera de un proyecto sobre otra del mismo bloque (fijados / resto) mueve
    /// todas sus sesiones detrás o delante de las del otro (spec §4). Devuelve `true` si ha
    /// movido algo.
    @discardableResult
    func moveProject(_ moving: String, onto target: String) -> Bool {
        guard let ids = ProjectLayout.moveProject(moving, onto: target, sections: projectSections) else { return false }
        return reorderRegistry(sectionOrder: ids)
    }

    /// Línea al pasar un proyecto sobre otro: anclada en la primera sesión del destino, arriba
    /// si sube y abajo si baja. `nil` exactamente cuando `moveProject` no movería nada.
    func projectMarker(moving: String, onto target: String) -> InsertionMarker? {
        let sections = projectSections
        guard ProjectLayout.moveProject(moving, onto: target, sections: sections) != nil,
              let from = sections.firstIndex(where: { $0.key == moving }),
              let to = sections.firstIndex(where: { $0.key == target }),
              let anchor = sections[to].sessions.first
        else { return nil }
        return InsertionMarker(anchor: anchor, edge: from > to ? .top : .bottom)
    }

    /// Aplica al registro el orden de las sesiones de la barra; las que esperan su clave van al
    /// final, como en `orderedSessions`.
    private func reorderRegistry(sectionOrder ids: [UUID]) -> Bool {
        let full = ids + sessions.filter(\.awaitingProjectKey).map(\.id)
        guard full != registry.records.map(\.id) else { return false }
        registry.reorder(to: full)
        guard registry.records.map(\.id) == full else { return false }
        let byID = Dictionary(uniqueKeysWithValues: sessions.map { ($0.id, $0) })
        sessions = registry.records.compactMap { byID[$0.id] }
        refreshNames()
        save()
        return true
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
        // `rowTitles` lee el nombre del registro, que no se observa.
        registryRevision &+= 1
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

    /// Número ⌘1…⌘9 en el orden de la barra; las de proyectos plegados que no esperan no llevan.
    func shortcutNumber(for id: UUID) -> Int? {
        guard let i = numberedOrder.firstIndex(of: id), i < 9 else { return nil }
        return i + 1
    }

    /// Lanza la terminal de la sesión si aún no está lanzada. Si la carpeta ya no existe no
    /// lanza nada ni toca el registro: marca `folderMissing` y la interfaz lo explica.
    func launchIfNeeded(_ id: UUID) {
        guard let s = session(id), s.terminal == nil,
              var record = registry.records.first(where: { $0.id == id }) else { return }
        // Una terminal que siguió un `cd` a algo que ya no existe arranca en la primera madre que sí.
        let launchPath = TerminalDirectory.launchPath(stored: record.path, kind: record.kind) { path in
            var isDirectory: ObjCBool = false
            return FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) && isDirectory.boolValue
        }
        if launchPath != record.path {
            registry.update(id: id) { $0.path = launchPath }
            record.path = launchPath
            s.record = record
            refreshNames()
            registryRevision &+= 1
            save()
        }
        var isDirectory: ObjCBool = false
        let exists = FileManager.default.fileExists(atPath: record.path, isDirectory: &isDirectory)
        s.folderMissing = !(exists && isDirectory.boolValue)
        guard !s.folderMissing else { return }
        let command = LaunchCommand.make(record: record, mode: s.launchMode, settingsPath: settingsURL.path,
                                         allowContinue: allowsContinue(record))
        let terminal = TerminalSession(
            record: record,
            command: command,
            extraEnv: terminalExtraEnv()
        )
        terminal.onKeypress = { [weak self, weak s] dismissesDialog in
            guard let s else { return }
            // Un aviso de permiso que llegue después puede ser de un diálogo ya contestado.
            s.answeredSinceToolStart = true
            // Esc en un diálogo de permiso lo deniega y corta el turno (no llega `Stop`).
            let dismisses = dismissesDialog && s.pendingPermission != nil
            self?.setStatus(s, s.status.keypress(now: Date(), dismissesPermission: dismisses))
            // Claude Code cerrado: la tecla puede abrir (o cerrar) un programa a mano. El grupo en
            // primer plano cambia un instante después del Enter.
            if s.status == .claudeExited || s.recordKind == .terminal {
                Task { [weak self, weak s] in
                    try? await Task.sleep(for: .milliseconds(400))
                    guard let self, let s else { return }
                    self.refreshForegroundProgram(s)
                }
            }
        }
        terminal.onProcessExit = { [weak self] in
            self?.claudeExited(id)
        }
        terminal.onDirectoryChange = { [weak self] directory in
            self?.terminalDirectoryChanged(directory, for: id)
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

    /// Entorno propio de Taller para la terminal de una sesión: el socket de los hooks y, con zsh,
    /// la integración que hace que un `claude` escrito a mano los mande (`ShellIntegration`).
    private func terminalExtraEnv() -> [String: String] {
        var env = ShellIntegration.environment(base: ProcessInfo.processInfo.environment,
                                               directory: zshURL.path, settingsPath: settingsURL.path)
        env["TALLER_SOCKET"] = socketURL.path
        return env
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
        if s.recordKind == .claude { setClaudeWasRunning(true, id: id) }
        launchIfNeeded(id)
    }

    /// Claude Code se ha cerrado pero la shell sigue viva: escribe en ella la orden que
    /// retoma la conversación con `--settings`, para volver a tener estado en vivo.
    /// Devuelve `false` si no se ha escrito nada porque hay otro programa en primer plano (vim,
    /// unos tests…): la orden le llegaría a él.
    @discardableResult
    func openClaude(_ id: UUID) -> Bool {
        guard let s = session(id), s.recordKind == .claude, s.status == .claudeExited, !s.shellExited,
              let terminal = s.terminal,
              let record = registry.records.first(where: { $0.id == id }) else { return true }
        guard terminal.shellIsInForeground != false else { return false }
        // Ctrl-U borra lo que hubiera a medio escribir en la línea antes de la orden.
        terminal.send(text: "\u{15}" + LaunchCommand.claudeOnly(record: record, settingsPath: settingsURL.path,
                                                                   allowContinue: allowsContinue(record)) + "\r")
        return true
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

    /// Orden de la barra completo, plegadas incluidas: para ⌘⇧A (que despliega al llegar).
    private var order: [UUID] { orderedSessions.map(\.id) }

    /// Orden de la barra con número ⌘1…⌘9: sin las de proyectos plegados que no esperan. Es
    /// también el del que se elige la secundaria.
    private var numberedOrder: [UUID] { ProjectLayout.numbered(projectSections, waiting: waitingIDs) }

    private var waitingIDs: Set<UUID> { Set(attention.map(\.id)) }

    /// Sesiones visibles: la seleccionada y, en pantalla dividida, la secundaria.
    var visibleIDs: [UUID] {
        [selectedID, isSplit ? secondaryID : nil].compactMap { $0 }
    }

    private func launchVisible() {
        visibleIDs.forEach(launchIfNeeded)
    }

    /// Sesión para el panel secundario: primero entre las numeradas y, si las demás están en
    /// proyectos plegados, en el orden completo (quien la use despliega su proyecto). Así abrir,
    /// cerrar o recolocar la división encuentran la misma: hay división mientras haya dos sesiones.
    private func secondaryCandidate() -> UUID? {
        SessionLayout.secondary(order: numberedOrder, selected: selectedID, waiting: waitingIDs)
            ?? SessionLayout.secondary(order: ProjectLayout.order(projectSections), selected: selectedID, waiting: waitingIDs)
    }

    private func setSplit(_ on: Bool) {
        if on, let candidate = secondaryCandidate() {
            revealProject(of: candidate)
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
            lastSavedRegistry = try registry.save(to: sessionsURL, lastSaved: lastSavedRegistry)
        } catch {
            AppLog.error("No se pudo guardar sessions.json: \(error.localizedDescription)", category: "AppModel")
        }
    }
}
