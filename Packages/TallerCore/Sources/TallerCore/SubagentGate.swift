import Foundation

/// Subagentes en marcha de una sesión y el aviso de "Ha terminado" que se les retiene.
///
/// Los subagentes no avisan nunca. Con subagentes en segundo plano, Claude Code despierta al
/// agente principal cada vez que acaba uno, y cada uno de esos turnos cerraba con `Stop` y un
/// aviso. Mientras quede alguno en marcha el fin se guarda (`finishOwed`) y sale una sola vez,
/// cuando el principal termina sin ninguno pendiente.
public struct SubagentGate: Equatable, Sendable {
    /// Subagentes que han empezado (`SubagentStart`) y aún no han terminado (`SubagentStop`).
    public private(set) var running = 0
    /// Un turno del principal terminó con subagentes en marcha: su aviso queda pendiente.
    public private(set) var finishOwed = false

    public init() {}

    public mutating func started() {
        running += 1
    }

    /// Ha terminado un subagente. `true` si era el último y hay un aviso pendiente: quien llama
    /// lo da con `settle()` si el principal no vuelve a trabajar (normalmente sí vuelve, para
    /// recoger el resultado, y entonces lo da su `Stop`).
    public mutating func stopped() -> Bool {
        running = max(0, running - 1)
        return running == 0 && finishOwed
    }

    /// El principal acaba de pasar de trabajando a en reposo. `true` si se avisa ya; `false` si
    /// quedan subagentes y el aviso se retiene.
    public mutating func mainFinished() -> Bool {
        if running > 0 {
            finishOwed = true
            return false
        }
        finishOwed = false
        return true
    }

    /// Da el aviso pendiente si ya no queda ningún subagente: `true` si toca avisar ahora.
    public mutating func settle() -> Bool {
        guard finishOwed, running == 0 else { return false }
        finishOwed = false
        return true
    }

    /// Claude Code ha arrancado de nuevo o ha salido: no queda ningún subagente suyo.
    public mutating func reset() {
        self = SubagentGate()
    }
}
