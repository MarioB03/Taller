import Foundation

/// Un trozo de la ruta de la barra lateral: nombre que se pinta y carpeta a la que lleva.
/// `isRoot` marca el primero (`~` o `/`), que lleva directo sin abrir menú.
public struct PathCrumb: Equatable, Sendable {
    public let name: String
    public let path: String
    public let isRoot: Bool

    public init(name: String, path: String, isRoot: Bool) {
        self.name = name
        self.path = path
        self.isRoot = isRoot
    }
}

/// Un hueco de la ruta ya colapsada: un trozo visible o un `…` que guarda los que no caben.
public enum CrumbSlot: Equatable, Sendable {
    case crumb(PathCrumb)
    case ellipsis([PathCrumb])
}

/// La carpeta actual de «Abrir proyecto»: la que enseña el árbol de la barra lateral y de la que
/// parten ⌘N y «Otra carpeta…». Sustituye a la carpeta raíz de Ajustes (`ProjectFolders.rootKey`),
/// que solo se lee para estrenar la carpeta actual la primera vez.
public enum BrowseLocation {
    /// Clave de UserDefaults con la ruta de la carpeta actual.
    public static let key = "browseFolder"

    /// `path` si es una carpeta; si no, el primer antecesor que lo sea; en último caso `/`.
    public static func nearestExisting(_ path: String, isDirectory: (String) -> Bool) -> String {
        var current = path
        while current != "/" {
            if isDirectory(current) { return current }
            let parent = (current as NSString).deletingLastPathComponent
            current = parent.isEmpty ? "/" : parent
        }
        return "/"
    }

    /// Carpeta con la que se arranca: la guardada (o su primer antecesor que exista); si no hay,
    /// la raíz antigua de Ajustes (`legacyRoot`); si tampoco, `home/Desarrollo` si existe y, si
    /// no, `home`.
    public static func initial(
        stored: String?,
        legacyRoot: String?,
        home: String,
        isDirectory: (String) -> Bool
    ) -> String {
        let saved = (stored ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if saved.hasPrefix("/") {
            return nearestExisting(SessionRegistry.normalize(saved), isDirectory: isDirectory)
        }
        let legacy = (legacyRoot ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !legacy.isEmpty {
            return nearestExisting(ProjectFolders.root(stored: legacy).path, isDirectory: isDirectory)
        }
        let development = (home as NSString).appendingPathComponent("Desarrollo")
        return isDirectory(development) ? development : home
    }

    /// La carpeta actual según `defaults`, comprobada en el disco.
    public static func current(defaults: UserDefaults = .standard) -> URL {
        let path = initial(
            stored: defaults.string(forKey: key),
            legacyRoot: defaults.string(forKey: ProjectFolders.rootKey),
            home: NSHomeDirectory(),
            isDirectory: { path in
                var isDirectory: ObjCBool = false
                return FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) && isDirectory.boolValue
            })
        return URL(fileURLWithPath: path, isDirectory: true)
    }

    public static func save(_ url: URL, defaults: UserDefaults = .standard) {
        defaults.set(url.path, forKey: key)
    }

    // MARK: Ruta

    /// Trozos de `path`. Dentro de `home` (o `home` misma) empieza por `~`; fuera, por `/`. Se
    /// compara por componentes: `/Users/ana2` no está dentro de `/Users/ana`.
    public static func crumbs(for path: String, home: String) -> [PathCrumb] {
        let components = (path as NSString).pathComponents.filter { $0 != "/" }
        let homeComponents = (home as NSString).pathComponents.filter { $0 != "/" }
        var result: [PathCrumb]
        var current: String
        var rest: ArraySlice<String>
        if !homeComponents.isEmpty, components.starts(with: homeComponents) {
            current = "/" + homeComponents.joined(separator: "/")
            result = [PathCrumb(name: "~", path: current, isRoot: true)]
            rest = components.dropFirst(homeComponents.count)
        } else {
            current = "/"
            result = [PathCrumb(name: "/", path: "/", isRoot: true)]
            rest = components[...]
        }
        for name in rest {
            current = (current as NSString).appendingPathComponent(name)
            result.append(PathCrumb(name: name, path: current, isRoot: false))
        }
        return result
    }

    /// Si hay más de `maxVisible` trozos: el primero, un `…` con los del medio y los últimos
    /// `maxVisible - 2`. Si caben, todos.
    public static func collapse(_ crumbs: [PathCrumb], maxVisible: Int = 4) -> [CrumbSlot] {
        guard crumbs.count > maxVisible, maxVisible >= 3 else { return crumbs.map { .crumb($0) } }
        let tail = maxVisible - 2
        let hidden = Array(crumbs[1..<(crumbs.count - tail)])
        return [.crumb(crumbs[0]), .ellipsis(hidden)] + crumbs.suffix(tail).map { .crumb($0) }
    }
}
