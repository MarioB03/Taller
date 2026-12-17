import Foundation

/// Integración con zsh para que un `claude` escrito a mano en una terminal de Taller también
/// mande los hooks: sin el `--settings` de Taller, Claude Code no los carga y la app no se entera
/// de que está abierto.
///
/// Igual que hacen VS Code o Ghostty: la terminal arranca con `ZDOTDIR` apuntando a una carpeta de
/// Taller cuyos `.zshenv`, `.zprofile`, `.zshrc`, `.zlogin` y `.zlogout` cargan los del usuario
/// (con su `ZDOTDIR` puesto mientras tanto, así lo que dependa de él, como el historial o el
/// `.zcompdump`, sigue en su sitio) y vuelven a la de Taller. Al final del `.zshrc` se define la
/// función `claude`, que añade `--settings`. Una función va antes que el `PATH`: no la tapa el orden
/// que deje el `.zprofile` del usuario, y `command claude` sigue pasando por sus wrappers.
///
/// `ZDOTDIR` se queda apuntando a Taller en la shell: así también la reciben las shells hijas, como
/// el `exec "$SHELL" -l` que sigue a Claude Code en la orden de lanzamiento (`LaunchCommand`).
public enum ShellIntegration {
    /// Ruta del fichero de settings de Taller, para la función `claude`.
    public static let settingsVariable = "TALLER_CLAUDE_SETTINGS"
    /// `ZDOTDIR` del usuario (vacío si no tenía: se usa `$HOME`). Los ficheros de Taller lo
    /// actualizan si el `.zshenv` del usuario cambia su `ZDOTDIR`.
    public static let userZdotdirVariable = "TALLER_USER_ZDOTDIR"

    /// Ficheros de arranque de zsh que se sustituyen, en el orden en que zsh los lee.
    public static let startupFiles = [".zshenv", ".zprofile", ".zshrc", ".zlogin", ".zlogout"]

    /// Si `shell` (el `$SHELL` del usuario) es zsh. Con otra shell no se toca nada.
    public static func isZsh(_ shell: String?) -> Bool {
        guard let shell, !shell.isEmpty else { return false }
        return (shell as NSString).lastPathComponent == "zsh"
    }

    /// Variables que se añaden al entorno de la terminal. `directory` es la carpeta con los
    /// ficheros de `files()`. Sin zsh solo se fija la de settings (inofensiva).
    ///
    /// Si `base` ya trae el `ZDOTDIR` de Taller (Taller lanzado desde una terminal de Taller), el
    /// del usuario es el que guardó aquella en `TALLER_USER_ZDOTDIR`.
    public static func environment(base: [String: String], directory: String,
                                   settingsPath: String) -> [String: String] {
        var env = [settingsVariable: settingsPath]
        guard isZsh(base["SHELL"]) else { return env }
        let inherited = base["ZDOTDIR"] ?? ""
        env[userZdotdirVariable] = inherited == directory ? (base[userZdotdirVariable] ?? "") : inherited
        env["ZDOTDIR"] = directory
        return env
    }

    /// Contenido de cada fichero de arranque, por nombre.
    public static func files() -> [String: String] {
        Dictionary(uniqueKeysWithValues: startupFiles.map { ($0, script(for: $0)) })
    }

    /// Escribe los ficheros en `directory` (la crea si hace falta). Solo reescribe los que cambian.
    public static func install(in directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for (name, content) in files() {
            let url = directory.appendingPathComponent(name)
            let data = Data(content.utf8)
            if (try? Data(contentsOf: url)) == data { continue }
            try data.write(to: url, options: .atomic)
        }
    }

    static func script(for name: String) -> String {
        var lines = [
            "# Generado por Taller: carga el \(name) del usuario y define la función `claude`.",
            "# No lo edites: Taller lo reescribe al arrancar.",
            "__taller_zdotdir=$ZDOTDIR",
            "ZDOTDIR=${\(userZdotdirVariable):-$HOME}",
        ]
        if name == ".zshrc" {
            // El /etc/zshrc de macOS fija HISTFILE con el ZDOTDIR de Taller, que es el que había al
            // leerlo: el historial va al del usuario.
            lines.append(#"[[ $HISTFILE == "$__taller_zdotdir/.zsh_history" ]] && HISTFILE=$ZDOTDIR/.zsh_history"#)
        }
        lines += [
            "[[ -r $ZDOTDIR/\(name) ]] && builtin source $ZDOTDIR/\(name)",
            // El del usuario puede haber cambiado su ZDOTDIR (típico en .zshenv): los siguientes
            // ficheros se leen de ahí.
            "\(userZdotdirVariable)=$ZDOTDIR",
            "ZDOTDIR=$__taller_zdotdir",
            "unset __taller_zdotdir",
        ]
        if name == ".zshrc" { lines += claudeFunction + directoryReporter }
        return lines.joined(separator: "\n") + "\n"
    }

    /// Avisa a Taller de la carpeta de la shell con OSC 7 (`ESC ] 7 ; file:///ruta BEL`) antes de
    /// cada prompt, como VS Code o Ghostty: así la sesión de terminal sigue a la shell.
    ///
    /// - En `precmd` y no en `chpwd`: un `(cd sub && make)` dispara `chpwd` en el subshell sin
    ///   que la shell se mueva, y al salir de una zsh anidada la madre vuelve a avisar de la suya.
    /// - Sin nombre de máquina (`file:///…` es esta): `$HOST` se fija al arrancar zsh y macOS lo
    ///   cambia a veces al cambiar de red; con él, el aviso pasaría a parecer de otra máquina.
    /// - La ruta va codificada como URL byte a byte (`LC_ALL=C`), con `printf -v` (sin un
    ///   proceso por carácter).
    /// - Solo si la salida es una terminal: un `zsh -i` con la salida a un fichero o a una
    ///   tubería no debe llevar el aviso mezclado.
    static let directoryReporter = [
        "__taller_osc7() {",
        "  [[ -t 1 ]] || return 0",
        "  emulate -L zsh",
        "  local LC_ALL=C c url= hex i",
        "  for (( i = 1; i <= ${#PWD}; i++ )); do",
        "    c=${PWD[i]}",
        "    if [[ $c == [A-Za-z0-9/._~-] ]]; then url+=$c; else printf -v hex '%%%02X' \"'$c\"; url+=$hex; fi",
        "  done",
        "  printf '\\e]7;file://%s\\a' \"$url\"",
        "}",
        "autoload -Uz add-zsh-hook && add-zsh-hook precmd __taller_osc7",
    ]

    /// `claude` con el `--settings` de Taller delante, salvo que el usuario pase el suyo (Claude
    /// Code se quedaría solo con uno) o que ya tenga una función `claude` propia. Va delante del
    /// resto: también vale con subórdenes (`claude --settings … mcp list`).
    ///
    /// Tampoco dentro de Claude Code (`CLAUDECODE`): su herramienta Bash copia las funciones de la
    /// shell, y un `claude -p` lanzado desde ella mandaría hooks a la misma sesión de Taller (su
    /// `SessionEnd` la daría por cerrada).
    static let claudeFunction = [
        "if (( ! $+functions[claude] )); then",
        "  claude() {",
        "    [[ -n $CLAUDECODE ]] && { command claude \"$@\"; return }",
        "    local __taller_arg",
        "    for __taller_arg in \"$@\"; do",
        "      [[ $__taller_arg == --settings || $__taller_arg == --settings=* ]] && { command claude \"$@\"; return }",
        "    done",
        "    if [[ -n $\(settingsVariable) && -r $\(settingsVariable) ]]; then",
        "      command claude --settings \"$\(settingsVariable)\" \"$@\"",
        "    else",
        "      command claude \"$@\"",
        "    fi",
        "  }",
        "fi",
    ]
}
