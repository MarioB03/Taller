import Foundation

/// La statusline que Taller pone en sus sesiones (`taller-hook StatusLine`): reenvía a la app el
/// JSON que Claude Code manda a la statusline, del que sale el % de contexto real
/// (`context_window.used_percentage`), y después ejecuta la statusline del usuario con ese mismo
/// JSON para que la terminal se vea igual que sin Taller. Solo lee ajustes; nunca escribe.
public enum StatusLineRelay {
    /// Nombre del evento con el que `taller-hook` reenvía el JSON a la app.
    public static let event = "StatusLine"

    /// La `statusLine` de un fichero de ajustes de Claude Code.
    public struct Config: Equatable, Sendable {
        public var command: String
        public var padding: Int?
        public var refreshInterval: Int?

        public init(command: String, padding: Int? = nil, refreshInterval: Int? = nil) {
            self.command = command
            self.padding = padding
            self.refreshInterval = refreshInterval
        }
    }

    /// `statusLine` de tipo `command` de unos ajustes; `nil` si no hay o es la de Taller (un
    /// bucle: se llamaría a sí misma).
    public static func config(settings: Data?) -> Config? {
        guard let settings,
              let json = (try? JSONSerialization.jsonObject(with: settings)) as? [String: Any],
              let line = json["statusLine"] as? [String: Any],
              (line["type"] as? String ?? "command") == "command",
              let command = line["command"] as? String,
              !command.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !isTallerRelay(command) else { return nil }
        return Config(command: command, padding: int(line["padding"]), refreshInterval: int(line["refreshInterval"]))
    }

    /// Ficheros donde Claude Code buscaría la statusline sin Taller, del que más manda al que
    /// menos: los del proyecto y luego los del usuario.
    public static func settingsFiles(projectDir: String?, home: String) -> [URL] {
        var files: [URL] = []
        if let projectDir, !projectDir.isEmpty {
            let claude = URL(fileURLWithPath: projectDir).appendingPathComponent(".claude")
            files.append(claude.appendingPathComponent("settings.local.json"))
            files.append(claude.appendingPathComponent("settings.json"))
        }
        files.append(URL(fileURLWithPath: home).appendingPathComponent(".claude/settings.json"))
        return files
    }

    /// La statusline del usuario para un proyecto: la del primer fichero que la tenga.
    public static func userConfig(projectDir: String?, home: String,
                                  read: (URL) -> Data? = { try? Data(contentsOf: $0) }) -> Config? {
        for file in settingsFiles(projectDir: projectDir, home: home) {
            if let config = config(settings: read(file)) { return config }
        }
        return nil
    }

    /// `workspace.project_dir` (o `cwd`) del JSON de la statusline.
    public static func projectDir(fromPayload payload: Data) -> String? {
        guard let json = (try? JSONSerialization.jsonObject(with: payload)) as? [String: Any] else { return nil }
        let workspace = json["workspace"] as? [String: Any]
        let dir = workspace?["project_dir"] as? String ?? json["cwd"] as? String
        guard let dir, dir.hasPrefix("/") else { return nil }
        return dir
    }

    /// `context_window.used_percentage` del JSON de la statusline, entre 0 y 100.
    static func usedPercentage(_ json: [String: Any]) -> Double? {
        guard let window = json["context_window"] as? [String: Any],
              let n = window["used_percentage"] as? NSNumber,
              CFGetTypeID(n) != CFBooleanGetTypeID() else { return nil }
        let value = n.doubleValue
        guard value.isFinite else { return nil }
        return min(100, max(0, value))
    }

    static func isTallerRelay(_ command: String) -> Bool {
        command.contains("taller-hook")
    }

    private static func int(_ value: Any?) -> Int? {
        guard let n = value as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID() else { return nil }
        return n.intValue
    }
}
