import Foundation

/// Formato que viaja por el socket entre `taller-hook` y la app.
public struct HookEnvelope: Codable, Sendable {
    public let tallerSessionID: UUID
    public let event: String
    /// JSON original del hook (en base64 al codificar a JSON).
    public let payload: Data

    public init(tallerSessionID: UUID, event: String, payload: Data) {
        self.tallerSessionID = tallerSessionID
        self.event = event
        self.payload = payload
    }

    enum CodingKeys: String, CodingKey {
        case tallerSessionID = "taller_session"
        case event
        case payload
    }
}

/// Un mensaje del hook ya interpretado, con su JSON decodificado una sola vez. Se construye fuera
/// del hilo principal: un `PostToolUse` de un `Read` grande puede traer cerca de 1 MB.
public struct ParsedHook: Sendable {
    public let tallerSessionID: UUID
    /// `nil` si el evento es desconocido o el JSON está roto.
    public let event: HookEvent?
    /// `transcript_path` del payload (ver `TranscriptUsageReader.transcriptPath(fromHookPayload:)`).
    public let transcriptPath: String?
    /// `tool_name` de un `PreToolUse` o `PostToolUse`.
    public let toolName: String?
    /// Ruta absoluta normalizada (`normalizedPath(_:)`) del fichero que Claude Code acaba de editar:
    /// solo en `PostToolUse` de `editingTools` (no en `PreToolUse`: la edición aún puede denegarse
    /// o fallar, y `PostToolUse` solo llega si salió bien). `nil` en el resto o con una ruta relativa.
    public let editedFilePath: String?

    public init(_ envelope: HookEnvelope) {
        let json = (try? JSONSerialization.jsonObject(with: envelope.payload)) as? [String: Any]
        tallerSessionID = envelope.tallerSessionID
        event = HookEvent.parse(event: envelope.event, json: json)
        transcriptPath = TranscriptUsageReader.transcriptPath(fromHookJSON: json)
        toolName = json?["tool_name"] as? String
        editedFilePath = Self.editedFilePath(event: envelope.event, toolName: toolName,
                                             input: json?["tool_input"] as? [String: Any])
    }

    /// Herramientas de edición y el campo de `tool_input` que lleva la ruta.
    static let editingTools: [String: String] = [
        "Edit": "file_path", "MultiEdit": "file_path", "Write": "file_path", "NotebookEdit": "notebook_path",
    ]

    private static func editedFilePath(event: String, toolName: String?, input: [String: Any]?) -> String? {
        guard event == "PostToolUse", let toolName, let key = editingTools[toolName],
              let path = input?[key] as? String, path.hasPrefix("/") else { return nil }
        return normalizedPath(path)
    }

    /// Ruta absoluta estandarizada y con enlaces resueltos: así la misma ruta dicha por Claude Code
    /// y por git (`/tmp` y `/private/tmp`, carpetas enlazadas) se compara igual. Toca el disco.
    /// Los enlaces solo se resuelven en lo que existe: un fichero aún por crear (un `Write` nuevo)
    /// se resuelve por su carpeta existente más cercana y se le añade el resto.
    public static func normalizedPath(_ path: String) -> String {
        var existing = URL(fileURLWithPath: path).standardizedFileURL
        var rest: [String] = []
        while existing.path != "/", !FileManager.default.fileExists(atPath: existing.path) {
            rest.insert(existing.lastPathComponent, at: 0)
            existing.deleteLastPathComponent()
        }
        var resolved = existing.resolvingSymlinksInPath()
        for component in rest { resolved.appendPathComponent(component) }
        return resolved.path
    }

    /// Herramientas de Claude Code que no tocan el árbol de trabajo: tras ellas git no cambia.
    public static let readOnlyTools: Set<String> = [
        "Read", "Grep", "Glob", "LS", "WebFetch", "WebSearch", "TodoWrite", "TodoRead", "NotebookRead",
        "BashOutput", "ListMcpResourcesTool", "ReadMcpResourceTool",
    ]

    /// Si tras esta herramienta puede haber cambios en git que enseñar.
    public var mayChangeWorkingTree: Bool {
        guard let toolName else { return true }
        return !Self.readOnlyTools.contains(toolName)
    }
}

public enum HookEvent: Equatable, Sendable {
    /// `newProcess`: Claude Code acaba de arrancar (`source` `startup` o `resume`), no un
    /// `/clear` ni una compactación dentro del mismo proceso. Lo que hubiera antes (trabajando,
    /// esperando) era de un Claude Code que ya no existe.
    case sessionStart(claudeSessionID: String?, newProcess: Bool = false)
    case userPromptSubmit
    case preToolUse(tool: String, activity: String)
    case postToolUse
    case notification(message: String, isIdleReminder: Bool)
    /// Claude Code enseña el diálogo de permiso de una herramienta y espera la respuesta.
    case permissionPrompt(message: String)
    case stop
    /// Claude Code va a compactar la conversación (`/compact` o automático).
    case preCompact
    /// Ha terminado de compactar; `manual` si fue con `/compact` (no sigue ningún turno).
    case postCompact(manual: Bool)
    /// El turno terminó por un error de la API (límite de uso, autenticación…).
    case stopFailure(message: String)
    case processExited
    /// Claude Code ha pasado el JSON a la statusline de Taller (`StatusLineRelay`): el % de
    /// contexto que enseña él, si lo trae. No cambia el estado de la sesión.
    case statusLine(usedPercentage: Double?)
    /// Empieza o termina un subagente. No cambian el estado: solo retienen el aviso de fin
    /// (`SubagentGate`).
    case subagentStart
    case subagentStop

    /// Devuelve `nil` si el evento es desconocido o el JSON está roto.
    public static func parse(event: String, payload: Data) -> HookEvent? {
        parse(event: event, json: (try? JSONSerialization.jsonObject(with: payload)) as? [String: Any])
    }

    /// Como `parse(event:payload:)` con el JSON ya decodificado (`nil` si no lo era).
    static func parse(event: String, json decoded: [String: Any]?) -> HookEvent? {
        // `taller-hook` corta stdin en 1 MB: un payload enorme llega como JSON inválido.
        // Los eventos que no necesitan campos se aceptan igualmente.
        guard let json = decoded else {
            switch event {
            case "PostToolUse": return .postToolUse
            case "Stop": return .stop
            case "UserPromptSubmit": return .userPromptSubmit
            case "SessionEnd": return .processExited
            case "PreCompact": return .preCompact
            case "PostCompact": return .postCompact(manual: false)
            case "StopFailure": return .stopFailure(message: failureMessage(nil))
            case StatusLineRelay.event: return .statusLine(usedPercentage: nil)
            case "SubagentStart": return .subagentStart
            case "SubagentStop": return .subagentStop
            default: return nil
            }
        }

        switch event {
        case "SessionStart":
            let source = json["source"] as? String
            return .sessionStart(claudeSessionID: json["session_id"] as? String,
                                 newProcess: source == "startup" || source == "resume")
        case "UserPromptSubmit":
            return .userPromptSubmit
        case "PreToolUse":
            let tool = json["tool_name"] as? String ?? "Herramienta"
            let input = json["tool_input"] as? [String: Any] ?? [:]
            return .preToolUse(tool: tool, activity: activity(tool: tool, input: input))
        case "PostToolUse":
            return .postToolUse
        case "Notification":
            let message = json["message"] as? String ?? ""
            let type = json["notification_type"] as? String
            if let type {
                // Lista blanca: solo los tipos que piden atención o son el recordatorio.
                switch type {
                case "permission_prompt":
                    return .permissionPrompt(message: message)
                case "elicitation_dialog":
                    return .notification(message: message, isIdleReminder: false)
                case "idle_prompt":
                    return .notification(message: message, isIdleReminder: true)
                default:
                    return nil
                }
            }
            // Versiones sin `notification_type`: se distingue por el texto.
            let lower = message.lowercased()
            if lower.contains("needs your permission") { return .permissionPrompt(message: message) }
            let idle = lower.contains("waiting for your input")
            return .notification(message: message, isIdleReminder: idle)
        case "Stop":
            return .stop
        case "PreCompact":
            return .preCompact
        case "PostCompact":
            return .postCompact(manual: json["trigger"] as? String == "manual")
        case "StopFailure":
            return .stopFailure(message: failureMessage(json["error"] as? String))
        case StatusLineRelay.event:
            return .statusLine(usedPercentage: StatusLineRelay.usedPercentage(json))
        case "SubagentStart":
            return .subagentStart
        case "SubagentStop":
            return .subagentStop
        case "SessionEnd":
            // Claude Code ha terminado (p. ej. `/exit`) aunque la shell siga viva.
            // `/clear` también dispara SessionEnd, pero Claude Code sigue abierto.
            if json["reason"] as? String == "clear" { return nil }
            return .processExited
        default:
            return nil
        }
    }

    /// Texto del aviso para el `error` de `StopFailure`.
    static func failureMessage(_ error: String?) -> String {
        switch error {
        case nil, "": return "La respuesta falló"
        case "rate_limit": return "Has llegado al límite de uso"
        case "authentication_failed": return "Falló la autenticación con Anthropic"
        case "billing_error": return "Hay un problema con la facturación de tu cuenta"
        case "server_error": return "Error en los servidores de Anthropic"
        case "invalid_request": return "Anthropic rechazó la petición"
        case "max_output_tokens": return "La respuesta superó el máximo de tokens de salida"
        case let other?: return "La respuesta falló (\(other))"
        }
    }

    public static func activity(tool: String, input: [String: Any]) -> String {
        switch tool {
        case "Bash":
            guard let command = input["command"] as? String else { return tool }
            let (shown, truncated) = collapsedPrefix(command, limit: 40)
            guard !shown.isEmpty else { return tool }
            return "Bash · \(shown)" + (truncated ? "…" : "")
        case "Edit", "MultiEdit", "Write":
            guard let name = fileName(input) else { return tool }
            return "Editando \(name)"
        case "Read":
            guard let name = fileName(input) else { return tool }
            return "Leyendo \(name)"
        default:
            return tool
        }
    }

    /// Los primeros `limit` caracteres de `s` con cada racha de espacios y saltos de línea
    /// reducida a un espacio, sin espacios al principio ni al final. Recorre solo lo justo,
    /// así que un comando enorme no cuesta más que uno corto.
    static func collapsedPrefix(_ s: String, limit: Int) -> (text: String, truncated: Bool) {
        var out = ""
        var count = 0
        var pendingSpace = false
        for c in s {
            if c.isWhitespace {
                pendingSpace = count > 0
                continue
            }
            let needed = pendingSpace ? 2 : 1
            if count + needed > limit {
                if pendingSpace && count < limit { out.append(" ") }
                return (out, true)
            }
            if pendingSpace { out.append(" "); count += 1; pendingSpace = false }
            out.append(c)
            count += 1
        }
        return (out, false)
    }

    private static func fileName(_ input: [String: Any]) -> String? {
        guard let path = input["file_path"] as? String, !path.isEmpty else { return nil }
        return (path as NSString).lastPathComponent
    }
}
