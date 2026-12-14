import Foundation

/// Lo que el visor de ficheros enseña de un fichero: su texto por líneas, o por qué no se enseña.
///
/// Solo lee: nunca abre el fichero con otra aplicación ni lo ejecuta.
public enum FilePreview {
    /// Por encima de este tamaño no se lee: se avisa y se ofrece el editor.
    public static let maxBytes = 2 * 1024 * 1024

    /// Bytes del principio en los que se busca un byte nulo para dar el fichero por binario.
    static let binaryProbeBytes = 8192

    public enum Content: Equatable, Sendable {
        /// Texto UTF-8 partido por líneas, sin `\n` ni `\r` final. Un fichero vacío es `[""]`.
        case text([String])
        /// Tiene un byte nulo o bytes de control al principio: no es texto.
        case binary
        /// Pasa de `maxBytes`.
        case tooLarge(bytes: Int)
        /// No existe (borrado, o una ruta mal escrita).
        case missing
        /// No hay permiso o no es un fichero que se pueda leer.
        case unreadable
    }

    /// Cómo se enseña un fichero, por su extensión. SVG es texto: pintarlo cargaría lo que enlace.
    public enum Kind: Equatable, Sendable {
        case text, markdown, image, pdf
    }

    static let imageExtensions: Set<String> = ["png", "jpg", "jpeg", "gif", "heic", "heif", "webp", "tif", "tiff", "bmp", "ico", "icns"]

    public static func kind(ofPath path: String) -> Kind {
        switch (path as NSString).pathExtension.lowercased() {
        case let ext where imageExtensions.contains(ext): .image
        case "pdf": .pdf
        case "md", "markdown", "mdown", "mkd": .markdown
        default: .text
        }
    }

    /// La regla, sin tocar el disco. UTF-16 con BOM y UTF-8 son texto; lo demás, si no tiene
    /// bytes nulos ni de control al principio, se lee como Windows-1252 (Latin-1 con comillas
    /// tipográficas), que es lo que suelen ser los ficheros antiguos con tildes.
    public static func classify(_ data: Data) -> Content {
        let bom = Array(data.prefix(2))
        if bom == [0xFF, 0xFE] || bom == [0xFE, 0xFF] {
            guard data.count.isMultiple(of: 2), let text = String(data: data, encoding: .utf16) else { return .binary }
            return .text(lines(of: text))
        }
        let probe = data.prefix(binaryProbeBytes)
        if probe.contains(0) { return .binary }
        if let text = String(data: data, encoding: .utf8) { return .text(lines(of: text)) }
        // Tabulador, saltos de línea, salto de página y ESC (colores ANSI de un log) son texto.
        let textControls: Set<UInt8> = [0x09, 0x0A, 0x0C, 0x0D, 0x1B]
        guard !probe.contains(where: { $0 < 0x20 && !textControls.contains($0) || $0 == 0x7F }),
              let text = String(data: data, encoding: .windowsCP1252) ?? String(data: data, encoding: .isoLatin1)
        else { return .binary }
        return .text(lines(of: text))
    }

    private static func lines(of text: String) -> [String] {
        // En Swift `\r\n` es un solo `Character`: hay que nombrarlo aparte de `\n`.
        text.split(omittingEmptySubsequences: false) { $0 == "\n" || $0 == "\r\n" }.map(String.init)
    }

    /// La carpeta existente más cercana por encima de `path` (para ofrecerla cuando `path` no
    /// existe). `nil` si no queda ninguna por encima.
    public static func nearestExistingDirectory(of path: String) -> String? {
        var current = (path as NSString).deletingLastPathComponent
        while current != path, !current.isEmpty {
            var isDirectory: ObjCBool = false
            if FileManager.default.fileExists(atPath: current, isDirectory: &isDirectory), isDirectory.boolValue {
                return current
            }
            let parent = (current as NSString).deletingLastPathComponent
            if parent == current { return nil }
            current = parent
        }
        return nil
    }

    /// Lee el fichero de `path` si no pasa de `maxBytes`.
    /// Solo ficheros regulares, siguiendo los enlaces simbólicos: un dispositivo (`/dev/zero`) o
    /// una FIFO no acabarían nunca de leerse. Nunca lee más de `maxBytes + 1` bytes.
    public static func load(path: String) -> Content {
        let target = (path as NSString).resolvingSymlinksInPath
        guard FileManager.default.fileExists(atPath: target) else { return .missing }
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: target),
              attributes[.type] as? FileAttributeType == .typeRegular else { return .unreadable }
        let size = (attributes[.size] as? NSNumber)?.intValue ?? 0
        guard size <= maxBytes else { return .tooLarge(bytes: size) }
        guard let handle = FileHandle(forReadingAtPath: target) else { return .unreadable }
        defer { try? handle.close() }
        guard let data = try? handle.read(upToCount: maxBytes + 1) ?? Data() else { return .unreadable }
        // Pudo crecer entre la consulta del tamaño y la lectura.
        guard data.count <= maxBytes else { return .tooLarge(bytes: data.count) }
        return classify(data)
    }

    /// Caracteres de una línea que se pintan: una línea de 2 MB (`.min.js`, JSON en una línea)
    /// bloquearía el hilo principal al maquetarla.
    public static let maxDisplayedLineLength = 10_000

    /// `line` tal como se pinta: recortada a `maxDisplayedLineLength` con `…` al final.
    public static func displayLine(_ line: String) -> String {
        guard line.count > maxDisplayedLineLength else { return line }
        return line.prefix(maxDisplayedLineLength) + "…"
    }

    /// La línea a la que saltar, dentro del fichero: una línea de más va a la última. `nil` si no
    /// se pidió línea o el fichero no tiene ninguna.
    public static func targetLine(_ line: Int?, lineCount: Int) -> Int? {
        guard let line, lineCount > 0 else { return nil }
        return min(max(line, 1), lineCount)
    }

    /// Cómo se enseña `path` en la cabecera: relativa a `base` si cuelga de ella (`.` si es la
    /// misma), con `~` si cuelga de la carpeta personal, y si no, absoluta.
    public static func displayPath(_ path: String, base: String?) -> String {
        if let base, !base.isEmpty {
            if path == base { return "." }
            let prefix = base.hasSuffix("/") ? base : base + "/"
            if path.hasPrefix(prefix) { return String(path.dropFirst(prefix.count)) }
        }
        let home = NSHomeDirectory()
        if path == home { return "~" }
        if path.hasPrefix(home + "/") { return "~/" + path.dropFirst(home.count + 1) }
        return path
    }
}

/// Una entrada del listado de una carpeta en el visor.
public struct DirectoryEntry: Equatable, Sendable {
    public var name: String
    public var path: String
    /// Carpeta, o enlace simbólico a una carpeta.
    public var isDirectory: Bool

    public init(name: String, path: String, isDirectory: Bool) {
        self.name = name
        self.path = path
        self.isDirectory = isDirectory
    }
}

/// El contenido de una carpeta para el visor: carpetas primero, luego ficheros, por nombre.
/// Incluye los ocultos (`.env`, `.claude`).
public enum DirectoryListing {
    /// Lanza si la carpeta no existe o no se puede leer.
    public static func entries(atPath path: String) throws -> [DirectoryEntry] {
        let names = try FileManager.default.contentsOfDirectory(atPath: path)
        let base = path.hasSuffix("/") ? path : path + "/"
        let entries = names.map { name in
            let full = base + name
            var isDirectory: ObjCBool = false
            let exists = FileManager.default.fileExists(atPath: full, isDirectory: &isDirectory)
            return DirectoryEntry(name: name, path: full, isDirectory: exists && isDirectory.boolValue)
        }
        return sorted(entries)
    }

    /// La regla de orden, sin tocar el disco.
    public static func sorted(_ entries: [DirectoryEntry]) -> [DirectoryEntry] {
        entries.sorted { a, b in
            if a.isDirectory != b.isDirectory { return a.isDirectory }
            return a.name.localizedStandardCompare(b.name) == .orderedAscending
        }
    }
}
