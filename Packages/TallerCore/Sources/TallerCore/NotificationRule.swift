import Foundation

public enum NotificationKind: Equatable, Sendable {
    case waiting(message: String)
    case finished
}

/// Cuándo una transición de estado merece una notificación del sistema.
public enum NotificationRule {
    /// `holdFinish`: quedan subagentes en marcha y el fin se retiene (`SubagentGate`). La espera
    /// avisa igual: un permiso pendiente necesita respuesta aunque lo pida un subagente.
    public static func shouldNotify(
        old: SessionStatus,
        new: SessionStatus,
        appIsActive: Bool,
        isVisible: Bool,
        enabled: Bool,
        holdFinish: Bool = false
    ) -> NotificationKind? {
        guard enabled, !appIsActive || !isVisible else { return nil }
        switch (old, new) {
        case (.waiting, .waiting):
            return nil
        case (_, .waiting(let message)):
            return .waiting(message: message)
        case (.working, .idle):
            return holdFinish ? nil : .finished
        default:
            return nil
        }
    }

    /// Si la transición es la de terminar un turno (la que avisa "Ha terminado").
    public static func isFinish(old: SessionStatus, new: SessionStatus) -> Bool {
        if case .working = old, case .idle = new { return true }
        return false
    }

    /// El aviso de fin retenido mientras había subagentes, al darlo más tarde.
    public static func deferredFinish(appIsActive: Bool, isVisible: Bool, enabled: Bool) -> NotificationKind? {
        guard enabled, !appIsActive || !isVisible else { return nil }
        return .finished
    }
}
