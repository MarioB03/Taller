import Foundation

/// Lo que enseña el visor de ficheros: un fichero (y la línea a la que saltar) o una carpeta.
public enum FileLocation: Equatable, Sendable {
    case file(path: String, line: Int?)
    case directory(path: String)

    public var path: String {
        switch self {
        case .file(let path, _), .directory(let path): path
        }
    }
}

/// Dónde está el visor y por dónde ha pasado, para *Atrás* y *Subir*. Sin disco.
public struct FileBrowserHistory: Equatable, Sendable {
    public private(set) var current: FileLocation?
    private var back: [FileLocation] = []

    public init() {}

    public var canGoBack: Bool { !back.isEmpty }

    /// Hay algo a la vista y no es la raíz.
    public var canGoUp: Bool {
        guard let current else { return false }
        if case .directory(let path) = current { return path != "/" }
        return true
    }

    /// Pasa a `location`; lo que había queda para *Atrás*, salvo que sea lo mismo.
    public mutating func go(to location: FileLocation) {
        guard location != current else { return }
        if let current { back.append(current) }
        current = location
    }

    /// Vuelve a lo anterior. Sin historial no hace nada.
    public mutating func goBack() {
        guard let previous = back.popLast() else { return }
        current = previous
    }

    /// A la carpeta de arriba: la de un fichero es la suya; la de una carpeta, su padre.
    public mutating func goUp() {
        guard canGoUp, let current else { return }
        let parent = (current.path as NSString).deletingLastPathComponent
        go(to: .directory(path: parent.isEmpty ? "/" : parent))
    }

    /// Empieza de cero en `location` (un ⌘clic nuevo desde la terminal).
    public mutating func reset(to location: FileLocation) {
        back = []
        current = location
    }
}
