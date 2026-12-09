import Foundation

/// Gravedad del estado de una sesión para resumir un proyecto: de menos a más urgente.
public enum StatusRank: Int, Comparable, Sendable {
    case inactive, idle, working, waiting

    public static func < (lhs: StatusRank, rhs: StatusRank) -> Bool { lhs.rawValue < rhs.rawValue }
}

/// Lo que la barra necesita de una sesión para agruparla: una por sesión, en orden de registro.
public struct ProjectEntry: Equatable, Sendable {
    public let id: UUID
    public let projectKey: String
    public let rank: StatusRank

    public init(id: UUID, projectKey: String, rank: StatusRank) {
        self.id = id
        self.projectKey = projectKey
        self.rank = rank
    }
}

/// Un proyecto de la barra con todas sus sesiones, plegado o no.
public struct ProjectSection: Equatable, Sendable {
    public let key: String
    public let name: String
    public let pinned: Bool
    public let collapsed: Bool
    public let sessions: [UUID]   // todas, en orden de registro
    public let worst: StatusRank  // de todas sus sesiones

    public init(key: String, name: String, pinned: Bool, collapsed: Bool, sessions: [UUID], worst: StatusRank) {
        self.key = key
        self.name = name
        self.pinned = pinned
        self.collapsed = collapsed
        self.sessions = sessions
        self.worst = worst
    }
}

/// Línea de inserción al reordenar: la fila junto a la que se pinta y en qué borde.
public struct InsertionMarker: Equatable, Sendable {
    public enum Edge: Equatable, Sendable { case top, bottom }
    public let anchor: UUID   // fila junto a la que se pinta la línea
    public let edge: Edge

    public init(anchor: UUID, edge: Edge) {
        self.anchor = anchor
        self.edge = edge
    }
}

/// Orden de la barra lateral por proyectos (spec §2–§5). Lógica pura, sin estado.
public enum ProjectLayout {
    public static func rank(_ status: SessionStatus, kind: SessionKind) -> StatusRank {
        guard kind != .terminal else { return .inactive }
        return switch status {
        case .waiting: .waiting
        case .working: .working
        case .idle: .idle
        case .notStarted, .claudeExited: .inactive
        }
    }

    /// Proyectos fijados primero y luego el resto; dentro de cada bloque, por la posición de su
    /// primera sesión. Las sesiones de cada uno, en orden de registro. Una clave fijada sin
    /// sesiones no genera sección.
    public static func sections(_ entries: [ProjectEntry], pinned: Set<String>,
                                collapsed: Set<String>) -> [ProjectSection] {
        var keys: [String] = []
        var byKey: [String: [ProjectEntry]] = [:]
        for entry in entries {
            if byKey[entry.projectKey] == nil { keys.append(entry.projectKey) }
            byKey[entry.projectKey, default: []].append(entry)
        }
        let all = keys.map { key -> ProjectSection in
            let members = byKey[key] ?? []
            return ProjectSection(key: key, name: ProjectIdentity.name(key: key),
                                  pinned: pinned.contains(key), collapsed: collapsed.contains(key),
                                  sessions: members.map(\.id),
                                  worst: members.map(\.rank).max() ?? .inactive)
        }
        return all.filter(\.pinned) + all.filter { !$0.pinned }
    }

    /// Orden de la barra: las sesiones de cada sección, una sección tras otra.
    public static func order(_ sections: [ProjectSection]) -> [UUID] {
        sections.flatMap(\.sessions)
    }

    /// Ids con número ⌘1…⌘9, en orden: las sesiones de proyectos no plegados y las que esperan,
    /// aunque su proyecto esté plegado.
    public static func numbered(_ sections: [ProjectSection], waiting: Set<UUID>) -> [UUID] {
        sections.flatMap { section in
            section.collapsed ? section.sessions.filter(waiting.contains) : section.sessions
        }
    }

    /// Orden completo al soltar `moving` sobre `target`: solo dentro del mismo proyecto; antes de
    /// `target` si sube y después si baja. `nil` si no se permite o no cambia nada.
    public static func moveSession(_ moving: UUID, onto target: UUID, sections: [ProjectSection]) -> [UUID]? {
        guard let section = sections.first(where: { $0.sessions.contains(moving) && $0.sessions.contains(target) }),
              let reordered = moved(moving, onto: target, in: section.sessions)
        else { return nil }
        return sections.flatMap { $0.key == section.key ? reordered : $0.sessions }
    }

    /// Dónde pintar la línea al soltar una sesión: `nil` exactamente cuando `moveSession` es `nil`.
    /// Sube → borde superior del destino; baja → borde inferior.
    public static func sessionMarker(moving: UUID, onto target: UUID,
                                     sections: [ProjectSection]) -> InsertionMarker? {
        guard moveSession(moving, onto: target, sections: sections) != nil,
              let section = sections.first(where: { $0.sessions.contains(moving) }),
              let from = section.sessions.firstIndex(of: moving),
              let to = section.sessions.firstIndex(of: target)
        else { return nil }
        return InsertionMarker(anchor: target, edge: from > to ? .top : .bottom)
    }

    /// Orden completo al soltar un proyecto sobre otro del mismo bloque (fijados / resto), con
    /// todas sus sesiones. `nil` si no se permite o no cambia nada.
    public static func moveProject(_ moving: String, onto target: String, sections: [ProjectSection]) -> [UUID]? {
        guard let from = sections.firstIndex(where: { $0.key == moving }),
              let to = sections.firstIndex(where: { $0.key == target }),
              sections[from].pinned == sections[to].pinned, from != to
        else { return nil }
        var reordered = sections
        let section = reordered.remove(at: from)
        let index = reordered.firstIndex(where: { $0.key == target })!
        reordered.insert(section, at: from > to ? index : index + 1)
        return order(reordered)
    }

    /// Título de cada fila: nombre propio, si no la rama y, sin git, la carpeta. Los repetidos
    /// dentro del mismo proyecto llevan " · 2", " · 3" desde el segundo.
    public static func rowTitles(
        _ items: [(id: UUID, projectKey: String, customName: String?, branch: String?, folder: String)]
    ) -> [UUID: String] {
        var seen: [String: Int] = [:]   // proyecto + título → veces vista
        var titles: [UUID: String] = [:]
        for item in items {
            let base = item.customName ?? item.branch ?? item.folder
            let count = (seen["\(item.projectKey)\u{0}\(base)"] ?? 0) + 1
            seen["\(item.projectKey)\u{0}\(base)"] = count
            titles[item.id] = count == 1 ? base : "\(base) · \(count)"
        }
        return titles
    }

    /// Migración de "fijada" de sesión a proyecto: las claves de los registros fijados.
    public static func migratedPins(_ records: [SessionRecord], key: (SessionRecord) -> String) -> Set<String> {
        Set(records.filter(\.pinned).map(key))
    }

    /// Migración del color de sesión a proyecto: por clave, el del primer registro que lo tenga.
    public static func migratedColors(_ records: [SessionRecord], key: (SessionRecord) -> String) -> [String: Int] {
        var colors: [String: Int] = [:]
        for record in records {
            guard let color = record.colorIndex else { continue }
            let k = key(record)
            if colors[k] == nil { colors[k] = color }
        }
        return colors
    }

    // MARK: Privado

    private static func moved(_ moving: UUID, onto target: UUID, in ids: [UUID]) -> [UUID]? {
        guard moving != target, let from = ids.firstIndex(of: moving), let to = ids.firstIndex(of: target)
        else { return nil }
        var result = ids
        result.remove(at: from)
        let index = result.firstIndex(of: target)!
        result.insert(moving, at: from > to ? index : index + 1)
        return result
    }
}
