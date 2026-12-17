import AppKit
import CoreServices
import TallerCore

/// Órdenes que se envían a la app de música.
enum MusicCommand: Sendable {
    case playPause, next, previous
    /// Segundos desde el principio de la canción.
    case seek(Double)
}

/// Puente local con una app de música (Spotify o Apple Music) por Apple Events (`NSAppleScript`).
///
/// Todo el trabajo va en una cola serie propia: `NSAppleScript` no es seguro entre hilos y un
/// script puede tardar si la app está ocupada; la interfaz nunca espera. Antes de cada script se
/// comprueba que la app esté abierta, porque un `tell` la lanzaría.
final class MusicBridge: @unchecked Sendable {
    let service: MusicService
    private let scripts: MusicScripts
    private let queue: DispatchQueue

    init(service: MusicService) {
        self.service = service
        scripts = service.scripts
        queue = DispatchQueue(label: "local.taller.music.\(service.rawValue)", qos: .userInitiated)
    }

    /// La app está abierta ahora mismo (y no cerrándose). Es una primera criba: los scripts
    /// vuelven a comprobarlo en el momento de ejecutarse.
    var isRunning: Bool {
        NSRunningApplication.runningApplications(withBundleIdentifier: service.bundleID).contains { !$0.isTerminated }
    }

    /// Scripts compilados; solo se tocan desde `queue`.
    private var compiled: [String: NSAppleScript] = [:]

    // MARK: Permiso

    /// Cuánto se espera a que macOS conteste por el permiso antes de usar lo recordado.
    private static let permissionTimeout: DispatchTimeInterval = .seconds(3)
    /// Hay una pregunta de permiso sin contestar; mientras siga así no se lanza otra (cada una
    /// colgada se queda con un hilo). Solo se toca bajo `probeLock`.
    private var probeInFlight = false
    private let probeLock = NSLock()

    /// Estado del permiso de Automatización, sin mostrar nunca el aviso de macOS.
    ///
    /// La pregunta va en un hilo propio con tiempo límite: hay apps (Spotify 1.3.13) que la dejan
    /// colgada para siempre y bloquearía la cola. Sin respuesta se usa lo último que enseñó un script.
    func availability() async -> PlayerAvailability {
        await run {
            guard self.isRunning else { return .notRunning }
            let check = self.determinePermission()
            if case .status(let status) = check, ![0, -1743, -1744, -600].contains(status) {
                AppLog.error("Permiso de Automatización: estado \(status)", category: "Música")
            }
            return AutomationAccess.availability(check, remembered: self.remembered)
        }
    }

    /// Botón "Conectar": envía la consulta de verdad, que es la que hace salir el aviso de macOS
    /// si el permiso está sin decidir (bloquea la cola hasta que el usuario responde). El
    /// resultado queda recordado.
    func connect() async {
        await run { _ = self.execute(self.scripts.snapshot) }
    }

    /// Solo desde `queue`.
    private func determinePermission() -> AutomationCheck {
        probeLock.lock()
        if probeInFlight {
            probeLock.unlock()
            return .timedOut
        }
        probeInFlight = true
        probeLock.unlock()

        let target = NSAppleEventDescriptor(bundleIdentifier: service.bundleID)
        let result = ProbeResult()
        let done = DispatchSemaphore(value: 0)
        Thread.detachNewThread { [self] in
            let status = target.aeDesc.map {
                AEDeterminePermissionToAutomateTarget($0, typeWildCard, typeWildCard, false)
            } ?? OSStatus(errAEEventWouldRequireUserConsent)
            result.status = status
            probeLock.lock()
            probeInFlight = false
            probeLock.unlock()
            done.signal()
        }
        guard done.wait(timeout: .now() + Self.permissionTimeout) == .success else {
            return .timedOut
        }
        return .status(result.status)
    }

    /// Lo último que enseñó un script sobre el permiso.
    private var remembered: AutomationMemory? {
        UserDefaults.standard.string(forKey: service.automationMemoryKey).flatMap(AutomationMemory.init(rawValue:))
    }

    private func remember(scriptError: Int?) {
        guard let memory = AutomationAccess.memory(afterScriptError: scriptError) else { return }
        UserDefaults.standard.set(memory.rawValue, forKey: service.automationMemoryKey)
    }

    // MARK: Consultas

    /// Consulta completa: estado, posición y pista.
    func snapshot() async -> SpotifySnapshot? {
        await run {
            self.execute(self.scripts.snapshot)?.stringValue.flatMap {
                SpotifySnapshot.parse($0, durationInMilliseconds: self.service.durationInMilliseconds)
            }
        }
    }

    /// Solo la posición, en segundos.
    func position() async -> Double? {
        await run {
            self.execute(self.scripts.position)?.stringValue.flatMap(SpotifySnapshot.number)
        }
    }

    /// Bytes de la portada de la pista actual, para los servicios que la dan en local (Apple
    /// Music). `nil` si el servicio da una URL o la pista no tiene portada.
    func artworkData() async -> Data? {
        guard let source = scripts.artwork else { return nil }
        return await run {
            guard let data = self.execute(source)?.data, !data.isEmpty else { return nil }
            return data
        }
    }

    // MARK: Órdenes

    func send(_ command: MusicCommand) async {
        let source = switch command {
        case .playPause: scripts.playPause
        case .next: scripts.next
        case .previous: scripts.previous
        case .seek(let seconds): scripts.seek(seconds)
        }
        // El de seek cambia con cada valor: no se guarda compilado.
        let cache: Bool
        if case .seek = command { cache = false } else { cache = true }
        await run { _ = self.execute(source, cache: cache) }
    }

    // MARK: Privado

    private func run<T: Sendable>(_ work: @escaping @Sendable () -> T) async -> T {
        await withCheckedContinuation { continuation in
            queue.async { continuation.resume(returning: work()) }
        }
    }

    /// Solo desde `queue`. Devuelve el resultado, o `nil` si la app no está abierta o
    /// el script falla (el fallo se registra, no se muestra).
    private func execute(_ source: String, cache: Bool = true) -> NSAppleEventDescriptor? {
        dispatchPrecondition(condition: .onQueue(queue))
        guard self.isRunning else { return nil }
        let script: NSAppleScript
        if cache, let existing = compiled[source] {
            script = existing
        } else {
            guard let new = NSAppleScript(source: source) else { return nil }
            var compileError: NSDictionary?
            guard new.compileAndReturnError(&compileError) else {
                AppLog.error("No se pudo compilar el script de \(service.displayName): \(Self.describe(compileError))", category: "Música")
                return nil
            }
            if cache { compiled[source] = new }
            script = new
        }
        var error: NSDictionary?
        let result = script.executeAndReturnError(&error)
        remember(scriptError: error.map { $0[NSAppleScript.errorNumber] as? Int ?? 0 })
        if let error {
            AppLog.error("Script de \(service.displayName): \(Self.describe(error))", category: "Música")
            return nil
        }
        return result
    }

    /// Lo escribe el hilo de la pregunta antes de `signal()`; se lee después de `wait()`.
    private final class ProbeResult: @unchecked Sendable {
        var status: OSStatus = 0
    }

    private static func describe(_ error: NSDictionary?) -> String {
        guard let error else { return "desconocido" }
        let number = error[NSAppleScript.errorNumber] as? Int ?? 0
        let message = error[NSAppleScript.errorMessage] as? String ?? ""
        return "\(number) \(message)"
    }
}
