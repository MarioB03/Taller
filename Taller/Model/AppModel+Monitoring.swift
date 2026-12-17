import Foundation
import TallerCore

/// Estado de git y uso del transcript de cada sesión, leídos en segundo plano.
extension AppModel {
    // MARK: Temporizadores

    func startLoops() {
        loops.append(Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: AppModel.gitRefreshInterval)
                guard let self else { return }
                self.visibleIDs.forEach { self.refreshGit($0) }
                self.detectVanishedClaude()
                self.sessions.forEach { self.refreshForegroundProgram($0) }
            }
        })
        loops.append(Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                self.dailyUsage.refresh()
                try? await Task.sleep(for: DailyUsageModel.refreshInterval)
            }
        })
    }

    // MARK: Claude Code desaparecido

    /// Claude Code puede morir sin `SessionEnd` (crash, `kill`, falta de memoria): la orden es
    /// `claude …; exec $SHELL -l`, así que la shell sigue viva y la sesión se quedaría trabajando
    /// o esperando para siempre. Si en dos comprobaciones seguidas la shell está sola en primer
    /// plano, Claude Code ya no está. Solo mira las que trabajan o esperan: una llamada al
    /// sistema y un recorrido de procesos por sesión, sin git.
    ///
    /// En una terminal con un `claude` a mano dentro mira también las que están paradas: si
    /// muere sin `SessionEnd`, la fila debe volver a ser una terminal.
    func detectVanishedClaude() {
        for s in sessions where s.kind == .claude && !s.shellExited {
            switch s.status {
            case .working, .waiting: break
            case .idle where s.hostsClaude: break
            default:
                s.shellForegroundChecks = 0
                continue
            }
            guard s.terminal?.shellIsInForeground == true else {
                s.shellForegroundChecks = 0
                continue
            }
            s.shellForegroundChecks += 1
            guard s.shellForegroundChecks >= 2 else { continue }
            s.shellForegroundChecks = 0
            AppLog.error("Claude Code ya no está en la sesión \(s.id) y no avisó al salir", category: "AppModel")
            s.lastTool = nil
            s.toolsInFlight = 0
            s.subagents.reset()
            setStatus(s, s.status.reduce(.processExited, now: Date()))
            setPendingPermission(s, nil)
            if s.recordKind == .claude { setClaudeWasRunning(false, id: s.id) }
            releaseHostedClaude(s)
        }
    }

    // MARK: Programa en primer plano

    /// Con Claude Code cerrado (shell viva), mira si hay un programa delante de la shell. Un
    /// `claude` escrito a mano en zsh lleva los hooks (`ShellIntegration`), pero en otra shell, con
    /// un `--settings` propio o lanzado por otro programa no los manda: sin esto la
    /// barra "Claude Code se ha cerrado" seguiría a la vista con él abierto. Se llama en cada
    /// vuelta del temporizador y poco después de cada tecla (Enter tras `claude` o `/exit`).
    func refreshForegroundProgram(_ s: SessionModel) {
        let busy = s.kind == .claude && s.status == .claudeExited && !s.shellExited
            && s.terminal?.shellIsInForeground == false
        if s.programInForeground != busy { s.programInForeground = busy }
        // En una sesión de terminal, ¿se le puede escribir un `cd`? (ruta de la barra).
        if s.recordKind == .terminal {
            let terminalBusy = s.hostsClaude || s.shellExited || s.terminal?.shellIsInForeground != true
            if s.terminalBusy != terminalBusy { s.terminalBusy = terminalBusy }
        }
    }

    // MARK: Git

    /// Cada cuántas comprobaciones de git se vuelve a buscar el proyecto de Xcode.
    static let xcodeProjectEvery = 6

    func refreshGit(_ id: UUID) {
        guard let s = session(id) else { return }
        if s.gitRefreshInFlight {
            s.gitRefreshPending = true
            return
        }
        s.gitRefreshInFlight = true
        let url = URL(fileURLWithPath: s.record.path)
        // El proyecto de Xcode casi nunca cambia: se busca en la primera comprobación y luego una
        // de cada `xcodeProjectEvery` (recorre la carpeta), no en cada herramienta.
        let findProject = s.gitChecks % Self.xcodeProjectEvery == 0
        Task { [weak s] in
            let result = await GitInspector.check(at: url)
            let project = findProject
                ? await Task.detached(priority: .utility) { XcodeProject.find(in: url) }.value
                : nil
            guard let s else { return }
            s.gitRefreshInFlight = false
            let repeatRefresh = s.gitRefreshPending
            s.gitRefreshPending = false
            defer { if repeatRefresh { self.refreshGit(id) } }
            // Un tiempo excedido conserva lo último; solo "no es repo" lo borra.
            let info = result.applied(to: s.git)
            if s.git != info { s.git = info }
            // Solo con respuesta de git: un tiempo excedido no cambia el proyecto.
            switch result {
            case .repo(let info):
                // Sin `commonDir` (su `rev-parse` falló) no se sabe el repo: nada cambia.
                if let changed = info.changedPaths { self.fileClaims.gitChanged(changed, for: id) }
                guard let common = info.commonDir else { break }
                if s.isLinkedWorktree != info.isLinkedWorktree { s.isLinkedWorktree = info.isLinkedWorktree }
                self.setProjectKey(ProjectIdentity.key(path: url.path, commonDir: common), for: id)
            case .notRepo:
                // Una carpeta que ya no existe tampoco es repo: se queda en su proyecto.
                guard !s.folderMissing else { break }
                if s.isLinkedWorktree { s.isLinkedWorktree = false }
                self.setProjectKey(ProjectIdentity.key(path: url.path, commonDir: nil), for: id)
            case .unavailable:
                break
            }
            if findProject, s.xcodeProject != project { s.xcodeProject = project }
            s.gitChecks &+= 1
        }
    }

    /// Comprueba con git (solo `rev-parse`, sin el resto de `refreshGit`) la clave de proyecto
    /// guardada de la sesión y si es un worktree enlazado. Si la clave cambió (el repo se movió),
    /// se actualiza y la sesión se recoloca.
    func refreshRepoKey(_ id: UUID) {
        guard let s = session(id) else { return }
        let path = s.record.path
        Task { [weak s] in
            // Sin respuesta (no es repo o git falla) no toca la clave guardada.
            guard let identity = await GitInspector.repoIdentity(at: path), let s else { return }
            if s.isLinkedWorktree != identity.isLinkedWorktree { s.isLinkedWorktree = identity.isLinkedWorktree }
            self.setProjectKey(ProjectIdentity.key(path: path, commonDir: identity.key), for: id)
        }
    }

    /// Resuelve a la vez la clave de proyecto de las sesiones `ids` (en espera de ella) con
    /// `GitInspector.repoIdentity`. Las que no llegan en `projectKeyLimit` se colocan por ruta y
    /// se recolocan cuando llegue la respuesta. `settled` se llama al llegar todas o al vencer el
    /// límite, lo que pase antes (puede llamarse dos veces: debe ser idempotente). `resolved` se
    /// llama una vez, cuando git ha contestado por todas (clave real o fallo), aunque tarde más
    /// que el límite.
    func resolveProjectKeys(_ ids: [UUID], settled: (@MainActor () -> Void)? = nil,
                            resolved: (@MainActor () -> Void)? = nil) {
        let targets = ids.compactMap { id in session(id).map { (id: id, path: $0.record.path) } }
        Task { [weak self] in
            try? await Task.sleep(for: AppModel.projectKeyLimit)
            guard let self else { return }
            for target in targets where self.session(target.id)?.awaitingProjectKey == true {
                self.setProjectKey(ProjectIdentity.key(path: target.path, commonDir: nil), for: target.id)
            }
            settled?()
        }
        Task { [weak self] in
            await withTaskGroup(of: (UUID, String, (key: String, isLinkedWorktree: Bool)?).self) { group in
                for target in targets {
                    group.addTask { (target.id, target.path, await GitInspector.repoIdentity(at: target.path)) }
                }
                for await (id, path, identity) in group {
                    guard let self, let s = self.session(id) else { continue }
                    // Sin git (no es repo o falla): por ruta, si aún no tenía clave.
                    if identity == nil, !s.awaitingProjectKey { continue }
                    if let identity, s.isLinkedWorktree != identity.isLinkedWorktree {
                        s.isLinkedWorktree = identity.isLinkedWorktree
                    }
                    self.setProjectKey(ProjectIdentity.key(path: path, commonDir: identity?.key), for: id)
                }
            }
            settled?()
            resolved?()
        }
    }

    // MARK: Tokens

    /// Lee lo nuevo del transcript fuera del hilo principal. Sin solapes: si llega otra
    /// petición mientras hay una en curso, se repite al terminar.
    func refreshUsage(_ id: UUID) {
        guard let s = session(id), let reader = s.usageReader else { return }
        if s.usageRefreshInFlight {
            s.usageRefreshPending = true
            return
        }
        s.usageRefreshInFlight = true
        Task { [weak s] in
            let (updated, window) = await Task.detached(priority: .utility) {
                var r = reader
                r.update()
                // Solo lectura: la misma ventana con la que Claude Code calcula su statusline.
                let window = CompactWindow.resolve(
                    settings: try? Data(contentsOf: CompactWindow.userSettingsURL),
                    model: r.lastModel,
                    environment: ProcessInfo.processInfo.environment
                )
                return (r, window)
            }.value
            guard let s else { return }
            s.usageRefreshInFlight = false
            // Si entretanto cambió la conversación, este resultado ya no vale.
            if s.usageReader?.path == updated.path {
                s.usageReader = updated
                // Sin mensajes (o el fichero se reescribió y está vacío): el chip desaparece.
                let usage = updated.total.total > 0 ? updated.total : nil
                if s.tokenUsage != usage { s.tokenUsage = usage }
                let context = usage == nil ? nil : updated.last?.context
                if s.contextTokens != context { s.contextTokens = context }
                if s.compactWindow != window { s.compactWindow = window }
                if s.conversationTitle != updated.title { s.conversationTitle = updated.title }
                if s.lastPrompt != updated.lastPrompt { s.lastPrompt = updated.lastPrompt }
            }
            if s.usageRefreshPending {
                s.usageRefreshPending = false
                self.refreshUsage(id)
            }
        }
    }
}
