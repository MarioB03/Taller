import Foundation

/// Mitad de la zona de terminales donde se suelta una sesión para dividir.
public enum PaneSide: Equatable, Sendable { case left, right }

/// Decisiones puras de selección y agrupación de sesiones (sin AppKit ni estado).
public enum SessionLayout {
    /// Sesión para el panel secundario: la primera en `waiting` distinta de la
    /// seleccionada o, si no hay ninguna, la siguiente en orden (circular).
    /// `nil` si no hay otra sesión.
    public static func secondary(order: [UUID], selected: UUID?, waiting: Set<UUID>) -> UUID? {
        if let id = order.first(where: { $0 != selected && waiting.contains($0) }) {
            return id
        }
        guard let selected, let i = order.firstIndex(of: selected) else {
            return order.first { $0 != selected }
        }
        guard order.count > 1 else { return nil }
        return order[(i + 1) % order.count]
    }

    /// Paneles tras soltar `dragged` en `side` (spec §2). `order`: orden numerado de la barra.
    /// `nil` si no hay otra sesión con la que dividir. La izquierda es siempre la principal.
    public static func splitDrop(dragged: UUID, side: PaneSide, selected: UUID?, secondary current: UUID?,
                                 isSplit: Bool, order: [UUID], waiting: Set<UUID>) -> (primary: UUID, secondary: UUID)? {
        if isSplit, let left = selected, let right = current, left != right {
            // Con pantalla dividida: sustituye a la de esa mitad, o se intercambian si ya estaba
            // en la otra; en su misma mitad no cambia nada.
            switch side {
            case .left: return dragged == right ? (right, left) : (dragged, right)
            case .right: return dragged == left ? (right, left) : (left, dragged)
            }
        }
        // Sin dividir: la que estaba a la vista pasa a la otra mitad; si la soltada es esa misma,
        // la otra la elige `secondary` (la primera en espera o la siguiente).
        let other: UUID? = if let selected, selected != dragged {
            selected
        } else {
            secondary(order: order, selected: dragged, waiting: waiting)
        }
        guard let other, other != dragged else { return nil }
        switch side {
        case .left: return (dragged, other)
        case .right: return (other, dragged)
        }
    }

    /// Anchos de los dos paneles en pantalla dividida, descontando el separador de 1 pt (suman
    /// `total - 1`). La izquierda mide `fraction` del espacio útil, redondeada a puntos enteros y
    /// acotada para que ninguno baje de `minimum`; si no caben los dos con el mínimo, mitad y mitad.
    public static func splitWidths(total: CGFloat, fraction: Double, minimum: CGFloat) -> (left: CGFloat, right: CGFloat) {
        let available = max(0, total - 1)
        let left: CGFloat
        if available < 2 * minimum {
            left = (available / 2).rounded(.down)
        } else {
            let wanted = (available * CGFloat(fraction.isFinite ? fraction : 0.5)).rounded()
            left = min(max(wanted, minimum), available - minimum)
        }
        return (left, available - left)
    }

    /// Secundaria tras cambiar la seleccionada a `newSelected`. Una sesión nunca está en
    /// los dos paneles: si la nueva seleccionada era la secundaria, ocupa su sitio la que
    /// estaba seleccionada antes; si no hay, se aplica `secondary(order:selected:waiting:)`.
    public static func secondaryAfterSelecting(
        _ newSelected: UUID,
        previousSelected: UUID?,
        currentSecondary: UUID?,
        order: [UUID],
        waiting: Set<UUID>
    ) -> UUID? {
        guard currentSecondary == newSelected else { return currentSecondary }
        if let previousSelected, previousSelected != newSelected, order.contains(previousSelected) {
            return previousSelected
        }
        return secondary(order: order, selected: newSelected, waiting: waiting)
    }

    /// Selección tras quitar `removed` de `order` (el orden previo a quitarla). Si se
    /// quita la seleccionada, pasa a la que ocupa su posición o, si era la última, a la anterior.
    public static func selectionAfterRemoving(_ removed: UUID, from order: [UUID], selected: UUID?) -> UUID? {
        guard selected == removed else { return selected }
        guard let i = order.firstIndex(of: removed) else { return selected }
        let remaining = order.filter { $0 != removed }
        guard !remaining.isEmpty else { return nil }
        return remaining[min(i, remaining.count - 1)]
    }

    /// ⌘⇧A: la siguiente sesión en espera después de `current` en `order`, dando la vuelta.
    /// Nunca devuelve `current`; `nil` si no hay otra esperando.
    public static func nextWaiting(after current: UUID?, order: [UUID], waiting: Set<UUID>) -> UUID? {
        guard !order.isEmpty else { return nil }
        let start = current.flatMap { order.firstIndex(of: $0) } ?? -1
        for offset in 1...order.count {
            let id = order[(start + offset) % order.count]
            if id != current && waiting.contains(id) { return id }
        }
        return nil
    }

    /// Grupo "Necesitan tu atención" (solo `waiting`) y el resto, conservando el orden.
    public static func partition<T>(
        _ items: [T],
        status: (T) -> SessionStatus
    ) -> (attention: [T], others: [T]) {
        var attention: [T] = []
        var others: [T] = []
        for item in items {
            if case .waiting = status(item) { attention.append(item) } else { others.append(item) }
        }
        return (attention, others)
    }

    /// Qué hace ⌘W.
    public enum CloseCommand: Equatable, Sendable {
        /// Cerrar la sesión con foco (con confirmación si está trabajando).
        case closeSession
        /// Cierre normal de la ventana clave (Ajustes, por ejemplo).
        case closeKeyWindow
        case nothing
    }

    /// ⌘W solo actúa sobre una sesión si la ventana clave es la principal y está visible;
    /// con otra ventana delante la cierra a ella. Con la principal oculta nunca cierra una sesión.
    public static func closeCommand(mainVisible: Bool, keyIsMain: Bool, hasKeyWindow: Bool) -> CloseCommand {
        guard hasKeyWindow else { return .nothing }
        if keyIsMain { return mainVisible ? .closeSession : .nothing }
        return .closeKeyWindow
    }

    /// Cerrar una sesión pide confirmación solo si está trabajando.
    public static func closeNeedsConfirmation(_ status: SessionStatus) -> Bool {
        if case .working = status { return true }
        return false
    }

    /// Estado de respaldo al lanzar la terminal, antes de que llegue ningún hook: con
    /// Claude Code arrancando, "listo"; solo la shell, "Claude Code cerrado".
    public static func statusAfterLaunch(launchesClaude: Bool, now: Date) -> SessionStatus {
        launchesClaude ? .idle(since: now) : .claudeExited
    }
}
