import Foundation
import Observation
import TallerCore

/// Estado vivo de una sesión en la interfaz. Lo persistente vive en `SessionRegistry`.
@Observable @MainActor
final class SessionModel: Identifiable {
    /// Instantánea del registro al crear el modelo. El id no cambia; la ruta solo en una sesión de
    /// terminal que sigue su `cd` (`AppModel.terminalDirectoryChanged`), que la renueva. Los campos
    /// de Claude actualizados (`claudeSessionID`, `claudeWasRunning`) están en el registro de `AppModel`.
    var record: SessionRecord
    var status: SessionStatus = .notStarted
    /// Cuándo pasó a esperar respuesta; `nil` si no está esperando. Lo mantiene `AppModel`.
    var waitingSince: Date?
    /// El permiso que Claude Code pide ahora, para responderlo desde la barra lateral o el aviso.
    /// `nil` si no espera un permiso (o espera otra cosa). Lo mantiene `AppModel`.
    var pendingPermission: PendingPermission?
    /// Para saber qué pide un permiso (ver `PendingPermission.from`): la última herramienta que
    /// empezó, cuántas siguen en curso en este turno y si el usuario pulsó una tecla en la
    /// terminal desde que empezó la última.
    @ObservationIgnored var lastTool: (tool: String, activity: String)?
    @ObservationIgnored var toolsInFlight = 0
    @ObservationIgnored var answeredSinceToolStart = false
    /// Subagentes en marcha y el aviso de fin que se les retiene. Lo mantiene `AppModel`.
    @ObservationIgnored var subagents = SubagentGate()
    /// Comprobaciones seguidas con la shell sola en primer plano mientras trabajaba o esperaba
    /// (`AppModel.detectVanishedClaude`).
    @ObservationIgnored var shellForegroundChecks = 0
    /// Con Claude Code cerrado, hay un programa delante de la shell: p. ej. un `claude` lanzado a
    /// mano sin los hooks de Taller (fuera de zsh o con su propio `--settings`), que no saca la
    /// sesión de `.claudeExited`.
    /// Oculta la barra "Claude Code se ha cerrado". Lo mantiene `AppModel.refreshForegroundProgram`.
    var programInForeground = false
    /// Sesión de terminal con algo delante de la shell (vim, un `npm test`…): la ruta de su barra
    /// no hace el `cd`. Lo mantiene `AppModel.refreshForegroundProgram`.
    var terminalBusy = false
    var git: GitInfo?
    /// Aún no se sabe su proyecto (sesión recién creada, o del arranque sin clave guardada): no
    /// sale en ninguna sección de la barra hasta que llega la clave o vence el límite de 0,5 s.
    /// Lo mantiene `AppModel`.
    var awaitingProjectKey = false
    /// La carpeta es un worktree enlazado (git-dir ≠ git-common-dir). Llega con la primera
    /// consulta a git; `false` hasta entonces. No se guarda. Lo mantiene `AppModel`.
    var isLinkedWorktree = false
    /// Sube cada vez que termina una comprobación de git (tras cada herramienta, cada `Stop` y
    /// cada 10 s si está a la vista): el panel de cambios se recarga con ella aunque los totales
    /// de `git` no cambien.
    var gitChecks = 0
    /// Conversación que se pidió retomar al abrir la sesión (⌘⇧R). Si Claude Code la retoma con
    /// otro id (bifurcada), el registro pasa a tener el nuevo; con este se sigue sabiendo que la
    /// original está abierta aquí.
    @ObservationIgnored var requestedConversationID: String?
    /// `nil` hasta que se lanza.
    var terminal: TerminalSession?
    /// Shell auxiliar (⌘J) en la misma carpeta, debajo de Claude Code. `nil` hasta abrirla y
    /// cuando su shell termina; oculta (`auxVisible == false`) sigue viva.
    var auxTerminal: TerminalSession?
    var auxVisible = false
    /// Dentro del panel, el teclado lo tiene la shell auxiliar y no Claude Code.
    var auxFocused = false
    /// La carpeta del repo no existía la última vez que se intentó lanzar.
    var folderMissing = false
    /// La shell de la terminal ha terminado: la terminal está muerta y hay que reabrirla.
    var shellExited = false
    /// `.xcworkspace` o `.xcodeproj` de la raíz del repo, si hay.
    var xcodeProject: URL?
    /// Tokens de la conversación actual de Claude Code (del transcript); `nil` hasta el primer
    /// `Stop` o `SessionStart` con transcript.
    var tokenUsage: TokenUsage?
    /// Lo que ocupa ahora la conversación (contexto de la última respuesta).
    var contextTokens: Int?
    /// Contexto respecto a la ventana del modelo; `nil` sin datos de tokens.
    var contextGauge: ContextGauge? {
        guard contextTokens != nil || reportedContextPercent != nil else { return nil }
        return ContextGauge(context: contextTokens ?? 0, window: compactWindow ?? Self.contextWindow,
                            reportedPercent: reportedContextPercent)
    }
    /// % de contexto que Claude Code pasó a la statusline de Taller (`StatusLineRelay`); manda
    /// sobre el calculado. `nil` hasta la primera vez y al cambiar de conversación.
    var reportedContextPercent: Double?
    /// Ventana de auto-compactado de Claude Code para el modelo de la conversación (de
    /// `~/.claude/settings.json`); `nil` si no hay: se usa la de Ajustes.
    var compactWindow: Int?
    /// Título de la conversación que pone Claude Code (del transcript).
    var conversationTitle: String?
    /// Último prompt del usuario en la conversación (del transcript).
    var lastPrompt: String?
    /// De qué va la sesión, en una línea: el título o, si no hay, el último prompt.
    var topic: String? { SessionText.topic(title: conversationTitle, lastPrompt: lastPrompt) }

    /// Clave de UserDefaults de la ventana de contexto (200k o 1M).
    static let contextWindowKey = "contextWindow"
    static var contextWindow: Int {
        let stored = UserDefaults.standard.integer(forKey: contextWindowKey)
        return stored > 0 ? stored : ContextGauge.standardWindow
    }

    /// Lector incremental del transcript; cambia si cambia la ruta (otra conversación).
    @ObservationIgnored var usageReader: TranscriptUsageReader?
    @ObservationIgnored var usageRefreshInFlight = false
    @ObservationIgnored var usageRefreshPending = false

    /// Modo con el que se lanzará: `.fresh` si se creó en esta ejecución, `.restore` si vino
    /// de disco o se reabre tras terminar la shell.
    @ObservationIgnored var launchMode: LaunchMode
    /// Evita refrescos de git solapados.
    @ObservationIgnored var gitRefreshInFlight = false
    /// Llegó una petición de refresco mientras había otro en curso: se repite al terminar.
    @ObservationIgnored var gitRefreshPending = false

    /// El del registro, aparte: `record` puede renovarse y no se lee fuera del actor principal.
    nonisolated let id: UUID
    /// Claude Code o terminal tal como se creó; no cambia en la vida de la sesión. Para lo que es
    /// del registro (argumentos, retomar conversaciones, `claudeWasRunning`).
    var recordKind: SessionKind { record.kind }
    /// Una terminal con un Claude Code arrancado a mano dentro (ver `HostedClaude`). Lo mantiene
    /// `AppModel` con los hooks y se apaga al salir Claude o la shell.
    var hostsClaude = false
    /// Cómo se trata ahora: una terminal con Claude dentro cuenta como sesión de Claude Code
    /// (estado en vivo, actividad, contexto, avisos).
    var kind: SessionKind { HostedClaude.effectiveKind(record.kind, hosting: hostsClaude) }

    /// Nombre de la carpeta y, si hay otra sesión de la misma antes en la lista, ` · N`. Lo
    /// mantiene `AppModel.refreshNames()`.
    var displayName: String

    init(record: SessionRecord, launchMode: LaunchMode) {
        self.record = record
        self.id = record.id
        self.launchMode = launchMode
        self.displayName = (record.path as NSString).lastPathComponent
    }
}
