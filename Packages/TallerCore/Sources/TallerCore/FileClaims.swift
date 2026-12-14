import Foundation

/// Otra sesión ha editado un fichero que esta sesión también tiene.
public struct FileClash: Equatable, Hashable, Sendable {
    /// Ruta absoluta normalizada (`ParsedHook.normalizedPath`).
    public let path: String
    public let other: UUID

    public init(path: String, other: UUID) {
        self.path = path
        self.other = other
    }
}

/// Un choque nuevo que hay que avisar a `session`.
public struct ClashNotice: Equatable, Sendable {
    public let session: UUID
    public let clash: FileClash

    public init(session: UUID, clash: FileClash) {
        self.session = session
        self.clash = clash
    }
}

/// Qué ficheros ha editado Claude Code en cada sesión y qué choques salen de ahí.
///
/// Una sesión tiene un fichero desde que lo edita hasta que git lo ha visto cambiado y luego deja
/// de verlo (commit o descartado), o hasta `release` (conversación nueva, sesión cerrada). Un
/// fichero que git nunca vio cambiado (nuevo sin seguimiento) solo se suelta con `release`.
public struct FileClaims: Equatable, Sendable {
    /// Sesión → fichero → git ya lo ha visto cambiado.
    private var claims: [UUID: [String: Bool]] = [:]
    /// Pares ya avisados por fichero: se quitan al soltar el fichero cualquiera de los dos.
    private var notified: Set<NotifiedPair> = []

    private struct NotifiedPair: Hashable, Sendable {
        let path: String
        let first: UUID
        let second: UUID

        init(path: String, _ x: UUID, _ y: UUID) {
            self.path = path
            (first, second) = x.uuidString < y.uuidString ? (x, y) : (y, x)
        }

        func involves(_ id: UUID) -> Bool { first == id || second == id }
    }

    public init() {}

    /// `session` va a editar `path`. Devuelve los choques nuevos que hay que avisar (uno por
    /// pareja y fichero mientras ninguna de las dos lo suelte), vistos desde `session`.
    public mutating func claim(_ path: String, by session: UUID) -> [ClashNotice] {
        if claims[session]?[path] == nil { claims[session, default: [:]][path] = false }
        var notices: [ClashNotice] = []
        for other in holders(of: path) where other != session {
            if notified.insert(NotifiedPair(path: path, session, other)).inserted {
                notices.append(ClashNotice(session: session, clash: FileClash(path: path, other: other)))
            }
        }
        return notices.sorted { $0.clash.other.uuidString < $1.clash.other.uuidString }
    }

    /// Ficheros con cambios que git ve ahora en el árbol de `session`: marca como vistos los que
    /// tiene y suelta los que git ya vio y ahora no.
    public mutating func gitChanged(_ paths: Set<String>, for session: UUID) {
        guard var held = claims[session] else { return }
        for (path, seen) in held {
            if paths.contains(path) {
                held[path] = true
            } else if seen {
                held[path] = nil
                forgetNotified(path: path, session: session)
            }
        }
        claims[session] = held.isEmpty ? nil : held
    }

    /// Suelta todo lo de `session`.
    public mutating func release(_ session: UUID) {
        claims[session] = nil
        notified = notified.filter { !$0.involves(session) }
    }

    /// Choques de `session`, por ruta y después por la otra sesión.
    public func clashes(for session: UUID) -> [FileClash] {
        guard let held = claims[session] else { return [] }
        var result: [FileClash] = []
        for path in held.keys.sorted() {
            let others = holders(of: path).filter { $0 != session }.sorted { $0.uuidString < $1.uuidString }
            result += others.map { FileClash(path: path, other: $0) }
        }
        return result
    }

    private func holders(of path: String) -> [UUID] {
        claims.compactMap { $0.value[path] != nil ? $0.key : nil }
    }

    private mutating func forgetNotified(path: String, session: UUID) {
        notified = notified.filter { !($0.path == path && $0.involves(session)) }
    }
}
