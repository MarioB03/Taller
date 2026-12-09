import Foundation

/// Lo que la barra necesita saber de una sesión para ordenarla: si está fijada y de qué repo es.
public struct SidebarEntry: Equatable, Sendable {
    public let id: UUID
    public let pinned: Bool
    /// `GitInfo.commonDir`; `nil` sin git o mientras no ha llegado la inspección (nunca se anida).
    public let repoKey: String?

    public init(id: UUID, pinned: Bool, repoKey: String?) {
        self.id = id
        self.pinned = pinned
        self.repoKey = repoKey
    }
}

public enum SidebarBlock: Equatable, Sendable { case pinned, others }

public struct SidebarRow: Equatable, Sendable {
    public let id: UUID
    public let block: SidebarBlock
    public let isChild: Bool      // sangría de nivel 1
    public let groupKey: String?  // repoKey solo si su grupo tiene ≥ 2 sesiones en el bloque
    public let childCount: Int    // en la cabeza de grupo, nº de hijas; 0 en las demás
    public let isHidden: Bool     // hija de un grupo plegado
}

public enum SidebarLayout {
    /// Orden de la barra (spec, "Orden visible"): fijadas y luego el resto; dentro de cada bloque,
    /// cada sesión cuyo repo ya apareció va detrás de la primera de su repo y de sus hermanas
    /// anteriores. Incluye ocultas y sesiones en espera, en su sitio.
    public static func rows(_ entries: [SidebarEntry], collapsed: Set<String>) -> [SidebarRow] {
        blockRows(entries.filter(\.pinned), block: .pinned, collapsed: collapsed)
            + blockRows(entries.filter { !$0.pinned }, block: .others, collapsed: collapsed)
    }

    /// Ids con número ⌘1…⌘9, en orden: las filas no ocultas (las que esperan incluidas).
    /// Devuelve todas; solo las nueve primeras llevan atajo.
    public static func numbered(_ rows: [SidebarRow]) -> [UUID] {
        rows.filter { !$0.isHidden }.map(\.id)
    }

    /// `items` en el orden de `rows` (el completo, ocultas incluidas): el de "Necesitan tu
    /// atención", ⌘K y el menú de la barra de menús. Los que no tienen fila van al final, en su
    /// orden de entrada.
    public static func ordered<T>(_ items: [T], rows: [SidebarRow], id: (T) -> UUID) -> [T] {
        let position = Dictionary(rows.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { first, _ in first })
        return items.enumerated()
            .sorted { lhs, rhs in
                let l = position[id(lhs.element)] ?? rows.count + lhs.offset
                let r = position[id(rhs.element)] ?? rows.count + rhs.offset
                return l < r
            }
            .map(\.element)
    }

    /// Lo que pinta un bloque: sin ocultas ni en espera. Si la cabeza de un grupo está en espera,
    /// la primera hija que quede pasa a cabeza (isChild false, childCount = hijas restantes;
    /// si quedan 0, sin groupKey).
    public static func displayRows(_ rows: [SidebarRow], block: SidebarBlock, waiting: Set<UUID>) -> [SidebarRow] {
        groups(rows.filter { $0.block == block }).flatMap { group -> [SidebarRow] in
            let remaining = group.filter { !waiting.contains($0.id) }
            guard let first = remaining.first else { return [] }
            let children = remaining.dropFirst()
            // La cabeza (real o provisional) cuenta las hijas que siguen en el bloque, aunque estén
            // plegadas; las que esperan salen arriba y no cuentan.
            let head = SidebarRow(
                id: first.id, block: first.block, isChild: false,
                groupKey: children.isEmpty ? nil : first.groupKey,
                childCount: children.count, isHidden: false)
            let visibleChildren = children.filter { !$0.isHidden }.map {
                SidebarRow(id: $0.id, block: $0.block, isChild: true, groupKey: $0.groupKey,
                           childCount: 0, isHidden: false)
            }
            return [head] + visibleChildren
        }
    }

    /// Nuevo orden completo (todas las filas, ocultas incluidas) al soltar `moving` sobre `target`,
    /// listo para `SessionRegistry.reorder(to:)`. `nil` si no se permite (spec, "Arrastrar").
    public static func reorder(moving: UUID, onto target: UUID, rows: [SidebarRow]) -> [UUID]? {
        guard moving != target,
              let from = rows.firstIndex(where: { $0.id == moving }),
              let to = rows.firstIndex(where: { $0.id == target }),
              rows[from].block == rows[to].block
        else { return nil }
        let ids = rows.map(\.id)
        let grouped = groups(rows).map { $0.map(\.id) }
        guard let movingGroup = grouped.firstIndex(where: { $0.contains(moving) }),
              let targetGroup = grouped.firstIndex(where: { $0.contains(target) })
        else { return nil }

        if rows[from].isChild {
            // Una hija solo se reordena dentro de su grupo: ocupa el sitio de `target`.
            guard movingGroup == targetGroup else { return nil }
            var result = ids
            result.remove(at: from)
            let targetIndex = result.firstIndex(of: target)!
            result.insert(moving, at: from < to ? targetIndex + 1 : targetIndex)
            return result
        }

        // Cabeza o suelta: se mueve el grupo entero, antes del de `target` si sube, después si baja.
        guard movingGroup != targetGroup else { return nil }
        var reordered = grouped
        let block = reordered.remove(at: movingGroup)
        let targetIndex = reordered.firstIndex(where: { $0.contains(target) })!
        reordered.insert(block, at: movingGroup < targetGroup ? targetIndex + 1 : targetIndex)
        return reordered.flatMap { $0 }
    }

    // MARK: Privado

    private static func blockRows(_ entries: [SidebarEntry], block: SidebarBlock,
                                  collapsed: Set<String>) -> [SidebarRow] {
        // Cada grupo se coloca donde aparece la primera de su repo; sin repo, cada una va sola.
        var groups: [[SidebarEntry]] = []
        var groupIndex: [String: Int] = [:]
        for entry in entries {
            if let key = entry.repoKey, let index = groupIndex[key] {
                groups[index].append(entry)
            } else {
                if let key = entry.repoKey { groupIndex[key] = groups.count }
                groups.append([entry])
            }
        }
        return groups.flatMap { group -> [SidebarRow] in
            let key = group.count > 1 ? group[0].repoKey : nil
            let folded = key.map(collapsed.contains) ?? false
            return group.enumerated().map { offset, entry in
                SidebarRow(id: entry.id, block: block, isChild: offset > 0, groupKey: key,
                           childCount: offset == 0 ? group.count - 1 : 0,
                           isHidden: offset > 0 && folded)
            }
        }
    }

    /// Parte filas ya ordenadas en grupos contiguos: una cabeza con sus hijas, o una suelta.
    private static func groups(_ rows: [SidebarRow]) -> [[SidebarRow]] {
        var result: [[SidebarRow]] = []
        for row in rows {
            if row.isChild, let last = result.last?.last, last.block == row.block,
               last.groupKey == row.groupKey {
                result[result.count - 1].append(row)
            } else {
                result.append([row])
            }
        }
        return result
    }
}
