import Foundation

/// Carpeta de una sesión de terminal: seguir los `cd` que avisa la shell (OSC 7) y escribir el
/// `cd` cuando el usuario elige una carpeta en la ruta de la barra superior.
public enum TerminalDirectory {
    /// Teclas para ir a `path`: `Ctrl-U` (borra lo que hubiera escrito en la línea), el `cd` con
    /// la ruta entrecomillada (sin expandir nada) y ↵. `builtin` para que no lo intercepte una
    /// función `cd` del usuario (zoxide con `--cmd cd`, por ejemplo).
    public static func cdKeystrokes(to path: String) -> String {
        "\u{15}builtin cd -- " + ShellQuote.quote(path) + "\r"
    }

    /// Carpeta en la que arrancar una sesión guardada en `stored`. Una de terminal puede haber
    /// seguido un `cd` a algo pasajero (`mktemp -d`, un USB): si ya no existe, arranca en la
    /// primera madre que exista. Una de Claude Code se queda con la suya, exista o no.
    public static func launchPath(stored: String, kind: SessionKind, isDirectory: (String) -> Bool) -> String {
        guard kind == .terminal else { return stored }
        return BrowseLocation.nearestExisting(stored, isDirectory: isDirectory)
    }

    /// La carpeta a la que hay que mover la sesión si la shell avisa de `reported` estando en
    /// `current`: la ruta normalizada si es de esta máquina y es otra carpeta; si no, `nil`.
    public static func followedPath(current: String, reported: TerminalLink.ShellDirectory) -> String? {
        guard case .local(let path) = reported else { return nil }
        let normalized = SessionRegistry.normalize(path)
        guard ProjectFolders.folderKey(normalized) != ProjectFolders.folderKey(current) else { return nil }
        return normalized
    }
}
