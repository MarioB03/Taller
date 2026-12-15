import Foundation

/// Genera el fichero de settings que se pasa a `claude --settings`
/// para registrar los hooks y la statusline de Taller.
public enum ClaudeSettings {
    public static let hookEvents = [
        "SessionStart", "UserPromptSubmit", "PreToolUse", "PostToolUse", "Notification", "Stop",
        "SessionEnd", "PreCompact", "PostCompact", "StopFailure", "SubagentStart", "SubagentStop",
    ]

    private static let eventsWithMatcher: Set<String> = ["PreToolUse", "PostToolUse"]

    /// Hooks de Taller y su statusline (`StatusLineRelay`), que copia el `padding` y el
    /// `refreshInterval` de la statusline del usuario, si tiene.
    public static func tallerHooks(hookPath: String, userStatusLine: StatusLineRelay.Config? = nil) -> [String: Any] {
        let quoted = ShellQuote.quote(hookPath)
        var hooks: [String: Any] = [:]
        for event in hookEvents {
            var entry: [String: Any] = [
                "hooks": [["type": "command", "command": "\(quoted) \(event)"]],
            ]
            if eventsWithMatcher.contains(event) {
                entry["matcher"] = "*"
            }
            hooks[event] = [entry]
        }
        var statusLine: [String: Any] = [
            "type": "command", "command": "\(quoted) \(StatusLineRelay.event)",
        ]
        if let padding = userStatusLine?.padding { statusLine["padding"] = padding }
        if let interval = userStatusLine?.refreshInterval { statusLine["refreshInterval"] = interval }
        return ["hooks": hooks, "statusLine": statusLine]
    }

    public static func writeSessionSettings(hookPath: String, userStatusLine: StatusLineRelay.Config? = nil,
                                            to url: URL) throws {
        let data = try JSONSerialization.data(
            withJSONObject: tallerHooks(hookPath: hookPath, userStatusLine: userStatusLine),
            options: [.prettyPrinted, .sortedKeys]
        )
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        try data.write(to: url, options: .atomic)
    }
}
