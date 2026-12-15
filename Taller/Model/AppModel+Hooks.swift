import AppKit
import Foundation
import TallerCore

/// Estado en vivo: eventos de los hooks de Claude Code, avisos e insignia del Dock.
extension AppModel {
    // MARK: Hooks

    func startHookServer() {
        do {
            let server = try HookServer(socketPath: socketURL.path) { [weak self] reason in
                // Llega desde el hilo del bucle de accept.
                Task { @MainActor in self?.liveStatusLost(reason) }
            }
            hookServer = server
            let stream = server.envelopes
            loops.append(Task { [weak self] in
                for await envelope in stream {
                    // El JSON se decodifica una vez y fuera del hilo principal; en orden de llegada.
                    let hook = await Task.detached(priority: .userInitiated) { ParsedHook(envelope) }.value
                    guard let self else { return }
                    self.handle(hook)
                }
            })
        } catch {
            // Sin servidor la app sigue funcionando, sin estado en vivo.
            liveStatusLost("No se pudo arrancar HookServer: \(String(describing: error))")
        }
    }

    private func handle(_ hook: ParsedHook) {
        // Siempre por TALLER_SESSION_ID, nunca por el session_id de Claude Code.
        guard let s = session(hook.tallerSessionID), let event = hook.event else { return }
        // Un `claude` escrito a mano en una terminal (lleva los hooks por `ShellIntegration`): con
        // `SessionStart` la terminal pasa a seguirlo como una sesión de Claude Code.
        let hosts = HostedClaude.reduce(s.hostsClaude, kind: s.recordKind, event: event)
        if hosts && !s.hostsClaude {
            s.hostsClaude = true
            // Cerrado de partida, como una sesión de Claude Code con Claude ya salido.
            s.status = .claudeExited
        }
        guard s.kind.followsClaudeStatus else { return }
        let id = s.id
        // Antes de `setStatus`: el aviso del sistema ya sale con los botones del permiso.
        switch event {
        case .preToolUse(let tool, let activity):
            s.lastTool = (tool, activity)
            s.toolsInFlight += 1
            s.answeredSinceToolStart = false
        case .postToolUse:
            s.toolsInFlight = max(0, s.toolsInFlight - 1)
        case .permissionPrompt(let message):
            setPendingPermission(s, PendingPermission.from(
                message: message, lastTool: s.lastTool, toolsInFlight: s.toolsInFlight,
                answeredSinceToolStart: s.answeredSinceToolStart
            ))
        case .notification(_, isIdleReminder: false):
            setPendingPermission(s, nil)
        case .userPromptSubmit, .stop, .stopFailure, .sessionStart, .processExited:
            // Turno nuevo o terminado: no queda ninguna herramienta en curso.
            s.lastTool = nil
            s.toolsInFlight = 0
            if case .stopFailure = event { setPendingPermission(s, nil) }
            // Claude Code nuevo o cerrado: sus subagentes ya no existen.
            switch event {
            case .processExited, .sessionStart(_, newProcess: true): s.subagents.reset()
            default: break
            }
        case .subagentStart:
            s.subagents.started()
        default:
            break
        }
        setStatus(s, s.status.reduce(event, now: Date()))
        // Ha terminado la última herramienta en curso con la sesión aún esperando: el diálogo
        // ya no está (se contestó sin pasar por el teclado de Taller, o el aviso llegó tarde).
        // Si queda otra en curso, puede ser la que pidió el permiso: se sigue esperando.
        if case .postToolUse = event, case .waiting = s.status, s.toolsInFlight == 0 {
            setStatus(s, s.status.keypress(now: Date()))
        }
        // Si el estado no ha pasado a esperar (p. ej. Claude Code ya había salido), `setStatus`
        // no ha cambiado nada y el permiso no se puede contestar: sin botones.
        if case .waiting = s.status {} else { setPendingPermission(s, nil) }
        if let path = hook.transcriptPath,
           s.usageReader?.path != path {
            // Otra conversación (sesión nueva, `/clear`, `--resume` de otra): se empieza de cero.
            fileClaims.release(id)
            s.usageReader = TranscriptUsageReader(path: path)
            s.tokenUsage = nil
            s.contextTokens = nil
            s.conversationTitle = nil
            s.lastPrompt = nil
            s.reportedContextPercent = nil
        }

        switch event {
        case .sessionStart(let claudeSessionID, _):
            // Solo se guarda si cambia algo: al restaurar N sesiones serían N escrituras iguales.
            // Una terminal no guarda nada: al reabrirla sigue abriendo solo la shell.
            if s.recordKind == .claude, let record = registry.records.first(where: { $0.id == id }),
               (claudeSessionID != nil && record.claudeSessionID != claudeSessionID) || !record.claudeWasRunning {
                registry.update(id: id) { record in
                    if let claudeSessionID { record.claudeSessionID = claudeSessionID }
                    record.claudeWasRunning = true
                }
                save()
            }
            refreshUsage(id)
        case .userPromptSubmit:
            // El tema de la sesión (último prompt) se ve sin esperar al final de la respuesta.
            refreshUsage(id)
        case .processExited:
            if s.recordKind == .claude { setClaudeWasRunning(false, id: id) }
        case .postToolUse:
            // Después del cambio de conversación de arriba, que suelta lo de la anterior.
            if let path = hook.editedFilePath { claimFile(path, by: id) }
            // Solo si la herramienta puede tocar el árbol y la sesión se ve: el resto se pone al
            // día con `Stop` o al seleccionarla. Son 4 o 5 procesos de git por herramienta.
            if hook.mayChangeWorkingTree, visibleIDs.contains(id) { refreshGit(id) }
        case .subagentStop:
            if s.subagents.stopped() { settleSubagentFinishSoon(id) }
        case .stop, .stopFailure:
            // El principal ha cerrado un turno sin pasar por trabajando (solo texto al recoger el
            // último subagente): el aviso retenido sale aquí.
            if case .stop = event, s.subagents.settle() {
                notifier.notifyDeferredFinish(session: s, appIsActive: NSApp.isActive,
                                              isVisible: visibleIDs.contains(id))
            }
            refreshGit(id)
            refreshUsage(id)
            dailyUsage.refresh()
        case .postCompact:
            // El contexto acaba de bajar: el chip de % lo refleja sin esperar al `Stop`.
            refreshUsage(id)
        case .statusLine(let percent):
            // Un JSON sin el dato (Claude Code antiguo, aún sin respuesta) no borra el último.
            if let percent, s.reportedContextPercent != percent { s.reportedContextPercent = percent }
        default:
            break
        }
        if s.hostsClaude && !hosts { releaseHostedClaude(s) }
    }

    /// Ha terminado el último subagente con el aviso de fin retenido. Lo normal es que Claude Code
    /// despierte al principal y su `Stop` dé el aviso; si a los pocos segundos sigue en reposo
    /// (o el `SubagentStop` llegó después de ese `Stop`), se da aquí.
    private func settleSubagentFinishSoon(_ id: UUID) {
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(5))
            guard let self, let s = self.session(id), case .idle = s.status, s.subagents.settle() else { return }
            self.notifier.notifyDeferredFinish(session: s, appIsActive: NSApp.isActive,
                                               isVisible: self.visibleIDs.contains(id))
        }
    }

    /// El Claude Code escrito a mano en una terminal ha salido (o ha desaparecido, o la shell ha
    /// terminado): la sesión vuelve a ser una terminal, sin rastro de la conversación.
    func releaseHostedClaude(_ s: SessionModel) {
        guard s.hostsClaude else { return }
        fileClaims.release(s.id)
        s.lastTool = nil
        s.toolsInFlight = 0
        s.subagents.reset()
        setStatus(s, s.status.reduce(.processExited, now: Date()))
        setPendingPermission(s, nil)
        s.hostsClaude = false
        s.usageReader = nil
        s.tokenUsage = nil
        s.contextTokens = nil
        s.conversationTitle = nil
        s.lastPrompt = nil
        s.reportedContextPercent = nil
        s.programInForeground = false
        updateDockBadge()
    }

    /// Claude Code de `id` ha editado `path`: se apunta y se avisa de los choques nuevos, uno por
    /// pareja y fichero, a la sesión que acaba de editar con el nombre de la otra.
    private func claimFile(_ path: String, by id: UUID) {
        for notice in fileClaims.claim(path, by: id) {
            guard let target = session(notice.session), session(notice.clash.other) != nil else { continue }
            // El nombre de la otra como sale en la barra (nombre propio o rama), para encontrarla.
            notifier.notifyClash(session: target, path: path, otherName: rowTitle(for: notice.clash.other))
        }
    }

    /// La shell de la terminal ha terminado.
    func claudeExited(_ id: UUID) {
        guard let s = session(id) else { return }
        s.shellExited = true
        s.subagents.reset()
        setStatus(s, s.status.reduce(.processExited, now: Date()))
        releaseHostedClaude(s)
        if s.recordKind == .claude { setClaudeWasRunning(false, id: id) }
    }

    func setClaudeWasRunning(_ value: Bool, id: UUID) {
        guard registry.records.first(where: { $0.id == id })?.claudeWasRunning != value else { return }
        registry.update(id: id) { $0.claudeWasRunning = value }
        save()
    }

    /// Único punto donde cambia el estado por eventos: compara antes y después para avisar.
    /// Una terminal no cambia nunca por aquí (ni hooks ni teclas): nunca espera ni avisa. Salvo
    /// mientras tiene dentro un `claude` escrito a mano (`hostsClaude`): entonces es como una de Claude.
    func setStatus(_ s: SessionModel, _ new: SessionStatus) {
        guard s.kind.followsClaudeStatus else { return }
        let old = s.status
        guard old != new else { return }
        s.status = new
        // Al cerrarse Claude Code no queda nada delante hasta la próxima comprobación.
        if s.programInForeground { s.programInForeground = false }
        switch (old, new) {
        case (.waiting, .waiting): break
        case (_, .waiting): s.waitingSince = Date()
        default:
            s.waitingSince = nil
            // Ya no espera: el permiso se contestó (aquí o en la terminal) o se canceló.
            setPendingPermission(s, nil)
        }
        // Con subagentes en marcha el fin del principal no avisa: se guarda para el último.
        let holdFinish = NotificationRule.isFinish(old: old, new: new) && !s.subagents.mainFinished()
        notifier.notifyIfNeeded(
            session: s, old: old, new: new,
            appIsActive: NSApp.isActive,
            isVisible: visibleIDs.contains(s.id),
            holdFinish: holdFinish
        )
        updateDockBadge()
    }

    // MARK: Dock

    /// Número de sesiones que esperan tu respuesta en el icono del Dock (vacío si ninguna).
    func updateDockBadge() {
        let label = SessionText.dockBadge(waitingCount: attention.count)
        if NSApp.dockTile.badgeLabel != label { NSApp.dockTile.badgeLabel = label }
    }
}
