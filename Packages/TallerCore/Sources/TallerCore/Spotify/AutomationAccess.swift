import Foundation

/// Resultado de preguntar a macOS por el permiso de Automatización
/// (`AEDeterminePermissionToAutomateTarget`).
public enum AutomationCheck: Equatable, Sendable {
    /// macOS contestó con este estado.
    case status(Int32)
    /// No contestó a tiempo. Spotify 1.3.13 deja la pregunta colgada para siempre, aunque
    /// atienda los scripts con normalidad.
    case timedOut
}

/// Lo último que un script enseñó sobre el permiso; se guarda en UserDefaults por servicio.
public enum AutomationMemory: String, Sendable {
    case connected, denied
}

/// Traduce la respuesta de macOS (o su ausencia) a la disponibilidad del reproductor.
public enum AutomationAccess {
    static let noErr: Int32 = 0
    /// `errAEEventNotPermitted`
    static let notPermitted: Int32 = -1743
    /// `errAEEventWouldRequireUserConsent`
    static let wouldRequireConsent: Int32 = -1744
    /// `procNotFound`
    static let processNotFound: Int32 = -600

    public static func availability(_ check: AutomationCheck, remembered: AutomationMemory?) -> PlayerAvailability {
        switch check {
        case .status(noErr): .connected
        case .status(wouldRequireConsent): .notConnected
        case .status(notPermitted): .denied
        case .status(processNotFound): .notRunning
        case .status: .notConnected
        case .timedOut:
            switch remembered {
            case .connected: .connected
            case .denied: .denied
            case nil: .notConnected
            }
        }
    }

    /// Qué se aprende del permiso tras ejecutar un script: sin error, hay permiso; con
    /// `errAEEventNotPermitted`, está denegado; cualquier otro fallo no dice nada (`nil`).
    public static func memory(afterScriptError error: Int?) -> AutomationMemory? {
        switch error {
        case nil: .connected
        case Int(notPermitted): .denied
        default: nil
        }
    }
}

extension MusicService {
    /// Clave de UserDefaults con el último `AutomationMemory` conocido del servicio.
    public var automationMemoryKey: String { "automationMemory.\(rawValue)" }
}
