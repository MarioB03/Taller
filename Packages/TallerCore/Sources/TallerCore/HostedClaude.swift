import Foundation

/// Un Claude Code arrancado a mano dentro de una sesión de tipo terminal (con los hooks que le
/// pone `ShellIntegration`). Mientras está abierto, la sesión se comporta como una de Claude Code:
/// estado en vivo, actividad, contexto y avisos. Cuando sale, vuelve a ser una terminal.
public enum HostedClaude {
    /// Si, tras `event`, una sesión de tipo `kind` tiene dentro un Claude Code a mano. Empieza con
    /// `SessionStart` y termina con `SessionEnd`. Solo `SessionStart` lo abre: un evento suelto que
    /// llegue tarde (la statusline tras salir) no debe dejar la terminal como si siguiera abierto.
    /// En una sesión de Claude Code siempre es `false`: ya sigue a Claude por sí misma.
    public static func reduce(_ hosting: Bool, kind: SessionKind, event: HookEvent) -> Bool {
        guard kind == .terminal else { return false }
        switch event {
        case .sessionStart: return true
        case .processExited: return false
        default: return hosting
        }
    }

    /// El tipo con el que se trata la sesión: una terminal con Claude dentro cuenta como de Claude.
    public static func effectiveKind(_ kind: SessionKind, hosting: Bool) -> SessionKind {
        kind == .terminal && hosting ? .claude : kind
    }

    /// Si la fila de la barra lleva el icono de Claude: con Claude Code abierto, sea una sesión de
    /// Claude Code o una terminal con uno a mano (`kind` es el tipo efectivo). Sin abrir aún o ya
    /// cerrado no lo lleva.
    public static func showsClaudeIcon(kind: SessionKind, status: SessionStatus) -> Bool {
        guard kind == .claude else { return false }
        switch status {
        case .idle, .working, .waiting: return true
        case .notStarted, .claudeExited: return false
        }
    }
}
