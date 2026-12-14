import Foundation
import Observation
import TallerCore

/// Estado del visor de ficheros (⌘clic en una ruta de la terminal): dónde está, por dónde ha
/// pasado y lo que se ha leído. Lee del disco fuera del hilo principal; un resultado que llega
/// tarde (ya se navegó a otro sitio) se descarta.
@Observable @MainActor
final class FileViewerModel {
    enum State: Equatable {
        case loading
        /// Líneas del fichero y la línea (desde 1) a la que saltar, si se pidió.
        case text(lines: [String], target: Int?)
        case directory([DirectoryEntry])
        case binary
        case tooLarge(bytes: Int)
        case unreadable
    }

    private(set) var history = FileBrowserHistory()
    private(set) var state: State = .loading
    /// Carpeta de la sesión con foco al abrir: la cabecera enseña las rutas relativas a ella.
    var baseDirectory: String?

    @ObservationIgnored private var token = 0
    @ObservationIgnored private var finishedToken = 0

    /// Empieza en `location`, sin historial (un ⌘clic nuevo).
    func open(_ location: FileLocation) {
        history.reset(to: location)
        load(changingLocation: true)
    }

    /// Entra en una carpeta o abre un fichero desde el propio visor.
    func navigate(to location: FileLocation) {
        history.go(to: location)
        load(changingLocation: true)
    }

    func goBack() {
        history.goBack()
        load(changingLocation: true)
    }

    func goUp() {
        history.goUp()
        load(changingLocation: true)
    }

    func reload() {
        load()
    }

    /// `changingLocation`: se va a otro sitio. Lo de antes se quita en el acto: si no, la vista
    /// del fichero anterior seguiría un momento con la ruta nueva en la cabecera y el fichero
    /// nuevo heredaría su desplazamiento.
    private func load(changingLocation: Bool = false) {
        guard let location = history.current else { return }
        token += 1
        let token = token
        if changingLocation { state = .loading }
        // Al recargar solo se pasa a "Leyendo…" si tarda: así no parpadea.
        Task {
            try? await Task.sleep(for: .milliseconds(120))
            if token == self.token, finishedToken != token { state = .loading }
        }
        Task {
            let result = await Task.detached(priority: .userInitiated) { Self.read(location) }.value
            guard token == self.token else { return }
            finishedToken = token
            if state != result { state = result }
        }
    }

    nonisolated private static func read(_ location: FileLocation) -> State {
        switch location {
        case .directory(let path):
            guard let entries = try? DirectoryListing.entries(atPath: path) else { return .unreadable }
            return .directory(entries)
        case .file(let path, let line):
            switch FilePreview.load(path: path) {
            case .text(let lines): return .text(lines: lines, target: FilePreview.targetLine(line, lineCount: lines.count))
            case .binary: return .binary
            case .tooLarge(let bytes): return .tooLarge(bytes: bytes)
            case .unreadable: return .unreadable
            }
        }
    }
}
