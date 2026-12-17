import Foundation

/// Textos de la interfaz derivados del estado de una sesión.
public enum SessionText {
    /// Línea de actividad de cada fila de la barra lateral. `waitingSince` es cuándo pasó a
    /// esperar respuesta: a partir del primer minuto se añade "· hace N min".
    /// Una terminal ya lanzada dice "Terminal" en lugar del estado de Claude Code.
    public static func activity(_ status: SessionStatus, now: Date, waitingSince: Date? = nil,
                                kind: SessionKind = .claude) -> String {
        if let label = terminalLabel(status, kind: kind) { return label }
        if case .waiting(let message) = status, let waitingSince {
            let minutes = Int(max(0, now.timeIntervalSince(waitingSince)) / 60)
            guard minutes >= 1 else { return message }
            let ago = "hace \(minutes) min"
            return message.isEmpty ? "Esperando · \(ago)" : "\(message) · \(ago)"
        }
        switch status {
        case .notStarted:
            return "Sin abrir"
        case .idle(let since):
            let minutes = Int(max(0, now.timeIntervalSince(since)) / 60)
            return minutes < 1 ? "Lista" : "Terminó hace \(minutes) min"
        case .working(let since, let activity):
            return "\(activity) · \(elapsed(from: since, to: now))"
        case .waiting(let message):
            return message
        case .claudeExited:
            return "Claude Code cerrado"
        }
    }

    /// Segunda línea de cada fila de la barra por proyectos, una sola frase: "Terminal"; con
    /// Claude Code, lo que hace y desde cuándo (trabajando), lo que pide (esperando) o el tema
    /// ("Lista" sin él). Sin "hace N min": la fila ya dice el estado con su icono.
    public static func rowDetail(_ status: SessionStatus, kind: SessionKind, topic: String?, folder: String,
                                 waitingSince: Date?, now: Date) -> String {
        if kind == .terminal { return "Terminal" }
        switch status {
        case .idle:
            if let topic, !topic.isEmpty { return topic }
            return "Lista"
        case .waiting(let message):
            return message.isEmpty ? "Esperando tu respuesta" : message
        default:
            return activity(status, now: now, kind: kind)
        }
    }

    /// Texto de la píldora de estado (barra superior, cabeceras de panel y ⌘K).
    public static func stateLabel(_ status: SessionStatus, kind: SessionKind = .claude) -> String {
        if let label = terminalLabel(status, kind: kind) { return label }
        return switch status {
        case .notStarted: "Sin abrir"
        case .idle: "Listo"
        case .working: "Trabajando"
        case .waiting: "Esperando tu respuesta"
        case .claudeExited: "Claude Code cerrado"
        }
    }

    /// "Terminal" para una terminal ya lanzada (sin abrir sigue siendo "Sin abrir"); `nil` para
    /// una sesión de Claude Code.
    private static func terminalLabel(_ status: SessionStatus, kind: SessionKind) -> String? {
        guard kind == .terminal, status != .notStarted else { return nil }
        return "Terminal"
    }

    /// Tiempo transcurrido como `m:ss` (los minutos no se limitan a 59).
    public static func elapsed(from start: Date, to now: Date) -> String {
        let seconds = Int(max(0, now.timeIntervalSince(start)))
        let s = seconds % 60
        return "\(seconds / 60):\(s < 10 ? "0" : "")\(s)"
    }

    /// Título de la acción de dividir en ⌘K y en el menú. `nil` con menos de dos
    /// sesiones (no hay con qué dividir), salvo que ya esté dividida.
    public static func splitActionTitle(isSplit: Bool, sessionCount: Int) -> String? {
        if isSplit { return "Quitar pantalla dividida" }
        return sessionCount > 1 ? "Dividir pantalla" : nil
    }

    /// Ayuda del botón de dividir de la barra superior (siempre habilitado).
    public static func splitButtonHelp(isSplit: Bool, sessionCount: Int) -> String {
        guard let title = splitActionTitle(isSplit: isSplit, sessionCount: sessionCount) else {
            return "Abre otra sesión para dividir la pantalla"
        }
        return "\(title) ⌘D"
    }

    /// Insignia del Dock: cuántas sesiones esperan respuesta; `nil` (sin insignia) si ninguna.
    /// Máximo de caracteres de una sesión en el menú de la barra de menús.
    public static let menuBarItemMaxLength = 80

    /// `Nombre — actividad` para el menú de la barra de menús, cortado con `…`.
    public static func menuBarItem(name: String, activity: String) -> String {
        let text = activity.isEmpty ? name : "\(name) — \(activity)"
        guard text.count > menuBarItemMaxLength else { return text }
        return String(text.prefix(menuBarItemMaxLength - 1)) + "…"
    }

    public static func dockBadge(waitingCount: Int) -> String? {
        waitingCount > 0 ? String(waitingCount) : nil
    }

    /// `↑2 ↓1` respecto a la rama remota; vacío si está al día o no hay remota.
    public static func aheadBehind(ahead: Int?, behind: Int?) -> String {
        var parts: [String] = []
        if let ahead, ahead > 0 { parts.append("↑\(ahead)") }
        if let behind, behind > 0 { parts.append("↓\(behind)") }
        return parts.joined(separator: " ")
    }

    /// Lectura en voz alta de `aheadBehind`.
    public static func aheadBehindSummary(ahead: Int?, behind: Int?) -> String {
        var parts: [String] = []
        if let ahead, ahead > 0 { parts.append("\(ahead) \(ahead == 1 ? "commit" : "commits") por subir") }
        if let behind, behind > 0 { parts.append("\(behind) \(behind == 1 ? "commit" : "commits") por bajar") }
        return parts.joined(separator: ", ")
    }

    /// `+add −del · N ficheros` (en singular con un fichero).
    public static func diffSummary(added: Int, deleted: Int, files: Int) -> String {
        "+\(added) −\(deleted) · \(files) \(files == 1 ? "fichero" : "ficheros")"
    }

    /// Ayuda de la marca de choque: el primer fichero (y cuántos más) y quién más los editó, en el
    /// orden en que llegan. Vacío sin choques.
    public static func clashHelp(_ clashes: [FileClash], name: (UUID) -> String) -> String {
        guard let first = clashes.first else { return "" }
        var paths: [String] = []
        var others: [UUID] = []
        for clash in clashes {
            if !paths.contains(clash.path) { paths.append(clash.path) }
            if !others.contains(clash.other) { others.append(clash.other) }
        }
        var files = (first.path as NSString).lastPathComponent
        if paths.count > 1 { files += " y \(paths.count - 1) más" }
        let names = others.map(name)
        let who = names.count == 1
            ? names[0]
            : names.dropLast().joined(separator: ", ") + " y " + names[names.count - 1]
        let pronoun = paths.count == 1 ? "lo" : "los"
        let verb = names.count == 1 ? "editó" : "editaron"
        return "\(files) también \(pronoun) \(verb) \(who)"
    }
}
