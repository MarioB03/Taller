import Foundation

public enum SessionStatus: Equatable, Sendable {
    case notStarted
    case idle(since: Date)
    case working(since: Date, activity: String)
    case waiting(message: String)
    case claudeExited

    static let thinking = "Pensando"
    static let compacting = "Compactando"

    public func reduce(_ event: HookEvent, now: Date) -> SessionStatus {
        if event == .processExited { return .claudeExited }

        switch event {
        case .sessionStart(_, let newProcess):
            switch self {
            case .notStarted, .idle, .claudeExited: return .idle(since: now)
            // Un Claude Code recién arrancado no puede estar a medias: lo anterior era de uno
            // que murió sin `SessionEnd`. Tras `/clear` o una compactación sigue el mismo.
            case .working, .waiting: return newProcess ? .idle(since: now) : self
            }

        case .userPromptSubmit:
            return working(activity: Self.thinking, now: now)

        case .preToolUse(_, let activity):
            // Mientras espera, una herramienta que empieza es de otro hilo (un subagente u otra
            // herramienta en paralelo): el diálogo sigue abierto. Se sale de la espera al
            // contestar (`keypress`) o con el siguiente evento de turno.
            if case .waiting = self { return self }
            return working(activity: activity, now: now)

        case .postToolUse:
            // Un PostToolUse tardío (tras Stop o con Claude cerrado) no reactiva la sesión, ni
            // el de otra herramienta en paralelo saca de la espera.
            return self

        case .notification(let message, let isIdleReminder):
            if isIdleReminder {
                // "Claude is waiting for your input": no está trabajando. Corrige lo que quedó en
                // trabajando sin `Stop` (un turno interrumpido con Esc).
                if case .working = self { return .idle(since: now) }
                return self
            }
            if self == .claudeExited { return self }
            return .waiting(message: message)

        case .permissionPrompt(let message):
            if self == .claudeExited { return self }
            return .waiting(message: message)

        case .stop:
            if self == .claudeExited { return self }
            return .idle(since: now)

        case .preCompact:
            return working(activity: Self.compacting, now: now)

        case .postCompact(let manual):
            // Solo cierra la compactación que abrió `preCompact`: tras `/compact` no sigue
            // ningún turno (y puede no llegar `Stop`); en una automática, Claude Code continúa.
            guard case .working(let since, Self.compacting) = self else { return self }
            return manual ? .idle(since: now) : .working(since: since, activity: Self.thinking)

        case .stopFailure(let message):
            if self == .claudeExited { return self }
            return .waiting(message: message)

        case .statusLine, .subagentStart, .subagentStop:
            return self

        case .processExited:
            return .claudeExited
        }
    }

    /// El usuario pulsa una tecla mientras se espera: se asume que responde. No caduca: el
    /// siguiente evento real (`Stop`, otra `Notification`…) lo corrige.
    ///
    /// `dismissesPermission`: la tecla cierra un diálogo de permiso sin aceptarlo (Esc, Ctrl-C).
    /// Claude Code corta el turno y no manda `Stop`: queda esperando un prompt, no trabajando.
    public func keypress(now: Date, dismissesPermission: Bool = false) -> SessionStatus {
        guard case .waiting = self else { return self }
        if dismissesPermission { return .idle(since: now) }
        return .working(since: now, activity: Self.thinking)
    }

    /// Pasa a `working` conservando `since` si ya estaba trabajando.
    private func working(activity: String, now: Date) -> SessionStatus {
        switch self {
        case .claudeExited:
            return self
        case .working(let since, _):
            return .working(since: since, activity: activity)
        default:
            return .working(since: now, activity: activity)
        }
    }
}
