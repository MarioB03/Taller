import Foundation

/// Lo que la barra necesita saber de una sesión para ordenarla: si está fijada, de qué repo es y
/// de quién cuelga.
public struct SidebarEntry: Equatable, Sendable {
    public let id: UUID
    public let pinned: Bool
    /// `GitInfo.commonDir`; `nil` sin git o mientras no ha llegado la inspección. Solo sirve para
    /// colocar un worktree sin padre bajo la carpeta principal de su repo.
    public let repoKey: String?
    /// `SessionRecord.parentID`: la sesión desde la que se creó. Se ignora si no está en el bloque.
    public let parentID: UUID?
    /// La carpeta es un worktree enlazado (`GitInfo.isLinkedWorktree`).
    public let isLinkedWorktree: Bool

    public init(id: UUID, pinned: Bool, repoKey: String?, parentID: UUID? = nil, isLinkedWorktree: Bool = false) {
        self.id = id
        self.pinned = pinned
        self.repoKey = repoKey
        self.parentID = parentID
        self.isLinkedWorktree = isLinkedWorktree
    }
}

public enum SidebarBlock: Equatable, Sendable { case pinned, others }

public struct SidebarRow: Equatable, Sendable {
    public let id: UUID
    public let block: SidebarBlock
    public let isChild: Bool      // sangría de nivel 1
    public let groupKey: String?  // uuidString de la cabeza, solo si su grupo tiene ≥ 2 sesiones
    public let childCount: Int    // en la cabeza de grupo, nº de hijas; 0 en las demás
    public let isHidden: Bool     // hija de un grupo plegado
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

public enum SidebarLayout {
    /// Orden de la barra (spec, "Orden visible" y "Anidar solo lo que tiene padre"): fijadas y
    /// luego el resto; dentro de cada bloque, cada grupo va donde aparece su cabeza y sus hijas
    /// detrás, en su orden de entrada. `collapsed` lleva el uuidString de las cabezas plegadas.
    /// Incluye ocultas y sesiones en espera, en su sitio.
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
        guard let plan = dropPlan(moving: moving, onto: target, rows: rows) else { return nil }

        if plan.movesChild {
            // Una hija ocupa el sitio de `target` dentro de su grupo.
            var result = rows.map(\.id)
            result.remove(at: plan.from)
            let targetIndex = result.firstIndex(of: target)!
            result.insert(moving, at: plan.movesUp ? targetIndex : targetIndex + 1)
            return result
        }

        // Cabeza o suelta: se mueve el grupo entero, antes del de `target` si sube, después si baja.
        var reordered = plan.grouped.map { $0.map(\.id) }
        let block = reordered.remove(at: plan.movingGroup)
        let targetIndex = reordered.firstIndex(where: { $0.contains(target) })!
        reordered.insert(block, at: plan.movesUp ? targetIndex : targetIndex + 1)
        return reordered.flatMap { $0 }
    }

    /// Dónde pintar la línea al soltar `moving` sobre `target`. `nil` exactamente cuando
    /// `reorder(moving:onto:rows:)` es `nil`. Sube → borde superior de la primera fila del destino
    /// efectivo (el grupo de `target` si se mueve un grupo); baja → borde inferior de su última fila visible.
    public static func insertionMarker(moving: UUID, onto target: UUID, rows: [SidebarRow]) -> InsertionMarker? {
        guard let plan = dropPlan(moving: moving, onto: target, rows: rows) else { return nil }
        if plan.movesChild {
            return InsertionMarker(anchor: target, edge: plan.movesUp ? .top : .bottom)
        }
        // Al mover un grupo la línea va en el límite del grupo de `target`, no entre sus filas.
        let group = plan.grouped[plan.targetGroup]
        if plan.movesUp { return InsertionMarker(anchor: group[0].id, edge: .top) }
        let last = group.last { !$0.isHidden } ?? group[0]
        return InsertionMarker(anchor: last.id, edge: .bottom)
    }

    // MARK: Privado

    /// Resolución común de `reorder` e `insertionMarker`: qué se mueve y hacia dónde.
    private struct DropPlan {
        let grouped: [[SidebarRow]]
        let from: Int          // índice de `moving` en las filas
        let to: Int            // índice de `target` en las filas
        let movingGroup: Int
        let targetGroup: Int
        let movesChild: Bool   // una hija dentro de su grupo; si no, el grupo entero de `moving`
        var movesUp: Bool { from > to }
    }

    /// `nil` si no se permite (spec, "Arrastrar"): misma fila, desconocida, otro bloque, una hija
    /// fuera de su grupo, una hija sobre su cabeza o una cabeza sobre su propio grupo.
    private static func dropPlan(moving: UUID, onto target: UUID, rows: [SidebarRow]) -> DropPlan? {
        guard moving != target,
              let from = rows.firstIndex(where: { $0.id == moving }),
              let to = rows.firstIndex(where: { $0.id == target }),
              rows[from].block == rows[to].block
        else { return nil }
        let grouped = groups(rows)
        guard let movingGroup = grouped.firstIndex(where: { $0.contains { $0.id == moving } }),
              let targetGroup = grouped.firstIndex(where: { $0.contains { $0.id == target } })
        else { return nil }
        let movesChild = rows[from].isChild
        // Una hija solo se reordena dentro de su grupo; una cabeza o suelta, solo fuera del suyo.
        guard movesChild == (movingGroup == targetGroup) else { return nil }
        // Con padres explícitos una hija no puede pasar a cabeza: soltarla sobre la suya no hace nada.
        if movesChild, !rows[to].isChild { return nil }
        return DropPlan(grouped: grouped, from: from, to: to, movingGroup: movingGroup,
                        targetGroup: targetGroup, movesChild: movesChild)
    }

    private static func blockRows(_ entries: [SidebarEntry], block: SidebarBlock,
                                  collapsed: Set<String>) -> [SidebarRow] {
        let heads = effectiveHeads(entries)
        // Cada grupo se coloca donde aparece su cabeza; las hijas, detrás en su orden de entrada.
        var children: [UUID: [SidebarEntry]] = [:]
        for entry in entries {
            if let head = heads[entry.id] { children[head, default: []].append(entry) }
        }
        let groups = entries.filter { heads[$0.id] == nil }.map { [$0] + (children[$0.id] ?? []) }
        return groups.flatMap { group -> [SidebarRow] in
            let key = group.count > 1 ? group[0].id.uuidString : nil
            let folded = key.map(collapsed.contains) ?? false
            return group.enumerated().map { offset, entry in
                SidebarRow(id: entry.id, block: block, isChild: offset > 0, groupKey: key,
                           childCount: offset == 0 ? group.count - 1 : 0,
                           isHidden: offset > 0 && folded)
            }
        }
    }

    /// Cabeza de grupo de cada entrada de un bloque que cuelga de otra (las que no aparecen son
    /// cabezas o sueltas). Un solo nivel: la cabeza es siempre una raíz.
    ///
    /// - Padre explícito: `parentID` si está en el bloque, subiendo hasta el primer antepasado sin
    ///   padre en el bloque. Un ciclo de padres se trata como si no hubiera padre explícito.
    /// - Worktree enlazado sin padre explícito: la primera entrada del bloque con su `repoKey`
    ///   que no es worktree enlazado y no cuelga de nadie (la carpeta principal), si la hay.
    ///   Si la raíz de una cadena es un worktree así, la cadena entera va bajo la principal.
    private static func effectiveHeads(_ entries: [SidebarEntry]) -> [UUID: UUID] {
        let byID = Dictionary(entries.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        func explicitParent(_ entry: SidebarEntry) -> SidebarEntry? {
            guard let parent = entry.parentID, parent != entry.id else { return nil }
            return byID[parent]
        }
        // Antepasado más alto por `parentID`; `nil` sin padre en el bloque o si hay un ciclo.
        func chainRoot(_ entry: SidebarEntry) -> SidebarEntry? {
            var seen: Set<UUID> = [entry.id]
            var current = entry
            while let parent = explicitParent(current) {
                guard seen.insert(parent.id).inserted else { return nil }
                current = parent
            }
            return current.id == entry.id ? nil : current
        }
        // Solo las que tienen antepasado en el bloque.
        let roots = Dictionary(entries.compactMap { entry in chainRoot(entry).map { (entry.id, $0) } },
                               uniquingKeysWith: { first, _ in first })
        // Carpeta principal de cada repo: la primera que no es worktree ni hija de otra.
        var mains: [String: SidebarEntry] = [:]
        for entry in entries where !entry.isLinkedWorktree && roots[entry.id] == nil {
            if let key = entry.repoKey, mains[key] == nil { mains[key] = entry }
        }
        func main(for entry: SidebarEntry) -> SidebarEntry? {
            guard entry.isLinkedWorktree, let key = entry.repoKey else { return nil }
            return mains[key]
        }

        var heads: [UUID: UUID] = [:]
        for entry in entries {
            if let root = roots[entry.id] {
                heads[entry.id] = (main(for: root) ?? root).id
            } else if let main = main(for: entry) {
                heads[entry.id] = main.id
            }
        }
        return heads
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
