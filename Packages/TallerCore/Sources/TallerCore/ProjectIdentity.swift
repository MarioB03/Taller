import Foundation

/// Identidad de proyecto de una sesión: todas las que cuelgan del mismo repo (sus worktrees
/// incluidos) comparten clave y se agrupan bajo el mismo nombre en la barra lateral.
public enum ProjectIdentity {
    /// Con git, el directorio común (`.git` del repo principal, igual en todos sus worktrees);
    /// sin git, la ruta de la carpeta con `..` y enlaces simbólicos resueltos.
    public static func key(path: String, commonDir: String?) -> String {
        if let commonDir { return commonDir }
        return URL(fileURLWithPath: path).standardizedFileURL.resolvingSymlinksInPath().path
    }

    /// Nombre legible de la clave: la carpeta del repo (la anterior a `.git`) o, si acaba en
    /// `.git` (repo desnudo), su nombre sin el sufijo.
    public static func name(key: String) -> String {
        let parts = key.split(separator: "/").map(String.init)
        guard var last = parts.last else { return key }
        if last == ".git", parts.count >= 2 { return parts[parts.count - 2] }
        if last.hasSuffix(".git"), last.count > 4 { last = String(last.dropLast(4)) }
        return last
    }
}
