import Foundation

/// Qué arranca una sesión: Claude Code o solo una terminal (la shell del usuario).
public enum SessionKind: String, Codable, Sendable {
    case claude, terminal

    /// Su estado sigue a Claude Code (eventos de los hooks y teclas mientras espera) y puede
    /// pedir atención. Una terminal no: nunca espera ni entra en *Necesitan tu atención*.
    public var followsClaudeStatus: Bool { self == .claude }
}

/// Una sesión persistida: una carpeta de repo y el estado de Claude en ella.
public struct SessionRecord: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    public var path: String
    public var claudeSessionID: String?
    public var claudeWasRunning: Bool
    /// Argumentos extra para `claude` en este repo (p. ej. `--model opus`), tal como los
    /// escribe el usuario: van a la línea de órdenes sin entrecomillar. `nil` si no hay.
    public var claudeArguments: String?
    /// Nombre que el usuario le da a la sesión en la barra lateral; `nil` usa el de la carpeta.
    public var customName: String?
    /// Fijada arriba en la barra lateral.
    public var pinned: Bool
    /// Color elegido por el usuario (índice en `0..<colorCount`); `nil` es el automático.
    public var colorIndex: Int?
    /// Sesión desde la que se creó esta (worktree, conversación retomada…): la barra la anida
    /// debajo. `nil` si se abrió suelta; si el padre ya no existe, se ignora.
    public var parentID: UUID?
    /// Claude Code (por defecto) o terminal sin Claude. No se escribe si es `.claude`.
    public var kind: SessionKind
    /// Proyecto al que pertenece (ver `ProjectIdentity`); `nil` hasta que se resuelve. Se escribe
    /// solo si existe, así una versión anterior de Taller lee el fichero sin problema.
    public var projectKey: String?

    /// Cuántos colores hay para elegir.
    public static let colorCount = 6

    public init(
        id: UUID = UUID(),
        path: String,
        claudeSessionID: String? = nil,
        claudeWasRunning: Bool = false,
        claudeArguments: String? = nil,
        customName: String? = nil,
        pinned: Bool = false,
        colorIndex: Int? = nil,
        parentID: UUID? = nil,
        kind: SessionKind = .claude,
        projectKey: String? = nil
    ) {
        self.id = id
        self.path = path
        self.claudeSessionID = claudeSessionID
        self.claudeWasRunning = claudeWasRunning
        self.claudeArguments = Self.cleanArguments(claudeArguments)
        self.customName = Self.cleanName(customName)
        self.pinned = pinned
        self.colorIndex = Self.cleanColor(colorIndex)
        self.parentID = parentID
        self.kind = kind
        self.projectKey = projectKey
    }

    /// El índice solo si cae en `0..<colorCount`; fuera de rango vuelve al color automático.
    public static func cleanColor(_ raw: Int?) -> Int? {
        guard let raw, (0..<colorCount).contains(raw) else { return nil }
        return raw
    }

    /// Una sola línea sin espacios sobrantes; vacío pasa a `nil`. Un salto de línea partiría la
    /// orden en dos, así que se sustituye por un espacio.
    public static func cleanArguments(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let oneLine = raw.components(separatedBy: .newlines).joined(separator: " ")
            .trimmingCharacters(in: .whitespaces)
        return oneLine.isEmpty ? nil : oneLine
    }

    /// Largo máximo del nombre propio: más no cabe en la fila de la barra lateral.
    public static let maxNameLength = 60

    /// Una sola línea sin espacios sobrantes y como mucho `maxNameLength` caracteres; vacío
    /// pasa a `nil` (vuelve el nombre de la carpeta).
    public static func cleanName(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let oneLine = raw.components(separatedBy: .newlines).joined(separator: " ")
            .trimmingCharacters(in: .whitespaces)
        return oneLine.isEmpty ? nil : String(oneLine.prefix(maxNameLength))
    }

    /// Por qué estos argumentos romperían la orden de arranque, o `nil` si son válidos. Van
    /// dentro de `claude …; exec "$SHELL" -l`, así que fuera de comillas no pueden llevar nada
    /// que corte o comente la orden (`; & | # < > ( )` o comillas invertidas) ni dejar una
    /// comilla o una `\` final sin cerrar.
    ///
    /// Dentro de comillas dobles la shell sigue sustituyendo órdenes, así que ahí tampoco se
    /// admite un `$(` ni una comilla invertida sin escapar: la orden se ejecutaría en cada
    /// arranque de la sesión. `$((…))` (aritmética) empieza por `$(` y cae con él. Sí se admite
    /// la expansión de variables (`"$HOME/x"`, `"${VAR}"`), las formas escapadas (`\$(`,
    /// `` \` ``) y cualquier cosa entre comillas simples, que es literal.
    ///
    /// Dos formas más engañarían a este recorrido y tampoco se admiten: `$'…'` fuera de
    /// comillas (ahí `\'` sí escapa, así que la comilla no cierra donde aquí se cree y lo que
    /// sigue quedaría fuera) y `${(…)…}` dentro de comillas dobles (los flags de zsh, como
    /// `(e)`, vuelven a evaluar el texto aunque el `$(` vaya escapado).
    public static func argumentsProblem(_ raw: String?) -> String? {
        guard let args = cleanArguments(raw) else { return nil }
        var quote: Character?
        var escaped = false
        // Si el carácter anterior fue un `$` sin escapar, y si los dos anteriores fueron `${`.
        var dollar = false
        var dollarBrace = false
        for c in args {
            if escaped { escaped = false; dollar = false; dollarBrace = false; continue }
            switch quote {
            case "'":
                if c == "'" { quote = nil }
            case "\"":
                if c == "\\" {
                    escaped = true
                } else if c == "\"" {
                    quote = nil
                } else if c == "`" || (c == "(" && (dollar || dollarBrace)) {
                    let found = c == "`" ? "`" : (dollar ? "$(" : "${(")
                    return "No se admite «\(found)» dentro de comillas dobles: ejecutaría una orden en cada arranque."
                }
            default:
                switch c {
                case "\\": escaped = true
                case "'" where dollar:
                    return "No se admite «$'» fuera de comillas: podría cortar la orden de arranque."
                case "'", "\"": quote = c
                case ";", "&", "|", "#", "<", ">", "(", ")", "`":
                    return "No se admite «\(c)» fuera de comillas: cortaría la orden de arranque."
                default: break
                }
            }
            dollarBrace = dollar && c == "{"
            dollar = c == "$"
        }
        if quote != nil { return "Falta cerrar una comilla." }
        if escaped { return "No puede terminar en «\\»." }
        return nil
    }

    enum CodingKeys: String, CodingKey {
        case id, path, claudeSessionID, claudeWasRunning, claudeArguments, customName, pinned, colorIndex,
             parentID, kind, projectKey
    }

    /// Tolera ficheros antiguos: las claves opcionales que falten toman su valor por defecto.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        path = try c.decode(String.self, forKey: .path)
        claudeSessionID = try c.decodeIfPresent(String.self, forKey: .claudeSessionID)
        claudeWasRunning = try c.decodeIfPresent(Bool.self, forKey: .claudeWasRunning) ?? false
        claudeArguments = Self.cleanArguments(try c.decodeIfPresent(String.self, forKey: .claudeArguments))
        customName = Self.cleanName(try c.decodeIfPresent(String.self, forKey: .customName))
        pinned = try c.decodeIfPresent(Bool.self, forKey: .pinned) ?? false
        colorIndex = Self.cleanColor(try c.decodeIfPresent(Int.self, forKey: .colorIndex))
        parentID = try c.decodeIfPresent(UUID.self, forKey: .parentID)
        kind = try c.decodeIfPresent(SessionKind.self, forKey: .kind) ?? .claude
        projectKey = try c.decodeIfPresent(String.self, forKey: .projectKey)
    }

    /// Como el sintetizado, pero sin escribir `kind` cuando es `.claude` (formato antiguo).
    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(path, forKey: .path)
        try c.encodeIfPresent(claudeSessionID, forKey: .claudeSessionID)
        try c.encode(claudeWasRunning, forKey: .claudeWasRunning)
        try c.encodeIfPresent(claudeArguments, forKey: .claudeArguments)
        try c.encodeIfPresent(customName, forKey: .customName)
        try c.encode(pinned, forKey: .pinned)
        try c.encodeIfPresent(colorIndex, forKey: .colorIndex)
        try c.encodeIfPresent(parentID, forKey: .parentID)
        if kind != .claude { try c.encode(kind, forKey: .kind) }
        try c.encodeIfPresent(projectKey, forKey: .projectKey)
    }
}
