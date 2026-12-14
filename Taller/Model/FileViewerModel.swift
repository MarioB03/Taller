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
        /// Líneas del fichero, la línea (desde 1) a la que saltar, si se pidió, y si es Markdown.
        case text(lines: [String], target: Int?, markdown: Bool)
        case directory([DirectoryEntry])
        /// Imagen o PDF: los lee la vista con AppKit.
        case image(path: String)
        case pdf(path: String)
        case binary
        case tooLarge(bytes: Int)
        /// No existe; `nearest` es la carpeta más cercana que sí, para ofrecerla.
        case missing(nearest: String?)
        case unreadable
    }

    /// Imágenes y PDF más grandes no se pintan: se ofrecen al editor.
    nonisolated static let maxMediaBytes = 64 * 1024 * 1024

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

    // MARK: Cambios en disco

    @ObservationIgnored private var watchTask: Task<Void, Never>?
    /// Sube cada vez que lo que se enseña cambia en disco: las imágenes y los PDF, cuyo estado no
    /// cambia (es la ruta), se vuelven a leer con él.
    private(set) var revision = 0

    /// Mientras el visor está en pantalla, mira cada segundo si lo que enseña ha cambiado en disco
    /// (Claude acaba de editar el fichero) y lo recarga. Por fecha y tamaño, no por eventos: así
    /// también se ve un fichero que se reemplaza entero al guardar.
    func startWatching() {
        guard watchTask == nil else { return }
        watchTask = Task { [weak self] in
            var last: Signature?
            var lastPath: String?
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard let self, let path = history.current?.path else { continue }
                let signature = await Task.detached(priority: .utility) { Self.signature(of: path) }.value
                if path == lastPath, signature != last {
                    revision += 1
                    reload()
                }
                last = signature
                lastPath = path
            }
        }
    }

    func stopWatching() {
        watchTask?.cancel()
        watchTask = nil
    }

    private struct Signature: Equatable, Sendable {
        var modified: Date?
        var size: Int?
        var exists: Bool
    }

    nonisolated private static func signature(of path: String) -> Signature {
        let attributes = try? FileManager.default.attributesOfItem(atPath: (path as NSString).resolvingSymlinksInPath)
        return Signature(modified: attributes?[.modificationDate] as? Date,
                         size: (attributes?[.size] as? NSNumber)?.intValue,
                         exists: attributes != nil)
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
            guard FileManager.default.fileExists(atPath: path) else {
                return .missing(nearest: FilePreview.nearestExistingDirectory(of: path))
            }
            guard let entries = try? DirectoryListing.entries(atPath: path) else { return .unreadable }
            return .directory(entries)
        case .file(let path, let line):
            let kind = FilePreview.kind(ofPath: path)
            if kind == .image || kind == .pdf {
                let target = (path as NSString).resolvingSymlinksInPath
                guard let attributes = try? FileManager.default.attributesOfItem(atPath: target) else {
                    return .missing(nearest: FilePreview.nearestExistingDirectory(of: path))
                }
                guard attributes[.type] as? FileAttributeType == .typeRegular else { return .unreadable }
                let size = (attributes[.size] as? NSNumber)?.intValue ?? 0
                guard size <= maxMediaBytes else { return .tooLarge(bytes: size) }
                return kind == .image ? .image(path: target) : .pdf(path: target)
            }
            switch FilePreview.load(path: path) {
            case .text(let lines):
                return .text(lines: lines, target: FilePreview.targetLine(line, lineCount: lines.count),
                             markdown: kind == .markdown)
            case .binary: return .binary
            case .tooLarge(let bytes): return .tooLarge(bytes: bytes)
            case .missing: return .missing(nearest: FilePreview.nearestExistingDirectory(of: path))
            case .unreadable: return .unreadable
            }
        }
    }
}
