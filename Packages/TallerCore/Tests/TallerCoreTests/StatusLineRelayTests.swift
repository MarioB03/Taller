import Foundation
import Testing
@testable import TallerCore

@Suite("StatusLineRelay")
struct StatusLineRelayTests {
    private func data(_ json: String) -> Data { Data(json.utf8) }

    @Test("Lee la statusline de tipo command con padding e intervalo")
    func config() {
        let settings = data(#"{"statusLine":{"type":"command","command":"atenea statusline","padding":1,"refreshInterval":60}}"#)
        #expect(StatusLineRelay.config(settings: settings)
            == .init(command: "atenea statusline", padding: 1, refreshInterval: 60))
    }

    @Test("Sin statusline, vacía, de otro tipo o la de Taller no cuenta")
    func configIgnored() {
        #expect(StatusLineRelay.config(settings: nil) == nil)
        #expect(StatusLineRelay.config(settings: data("{}")) == nil)
        #expect(StatusLineRelay.config(settings: data("no es json")) == nil)
        #expect(StatusLineRelay.config(settings: data(#"{"statusLine":{"type":"command","command":"  "}}"#)) == nil)
        #expect(StatusLineRelay.config(settings: data(#"{"statusLine":{"type":"static","command":"x"}}"#)) == nil)
        #expect(StatusLineRelay.config(settings: data(#"{"statusLine":{"command":"'/A/Taller.app/Contents/Helpers/taller-hook' StatusLine"}}"#)) == nil)
    }

    @Test("Busca primero en el proyecto (local y compartido) y luego en el usuario")
    func order() {
        let files = StatusLineRelay.settingsFiles(projectDir: "/p", home: "/h").map(\.path)
        #expect(files == ["/p/.claude/settings.local.json", "/p/.claude/settings.json", "/h/.claude/settings.json"])
        #expect(StatusLineRelay.settingsFiles(projectDir: nil, home: "/h").map(\.path) == ["/h/.claude/settings.json"])
    }

    @Test("Gana el primer fichero con statusline")
    func userConfig() {
        let contents: [String: String] = [
            "/p/.claude/settings.json": #"{"statusLine":{"command":"proyecto"}}"#,
            "/h/.claude/settings.json": #"{"statusLine":{"command":"usuario"}}"#,
        ]
        let read: (URL) -> Data? = { contents[$0.path].map { Data($0.utf8) } }
        #expect(StatusLineRelay.userConfig(projectDir: "/p", home: "/h", read: read)?.command == "proyecto")
        #expect(StatusLineRelay.userConfig(projectDir: "/otro", home: "/h", read: read)?.command == "usuario")
        #expect(StatusLineRelay.userConfig(projectDir: "/otro", home: "/nadie", read: read) == nil)
    }

    @Test("Carpeta del proyecto del JSON de la statusline")
    func projectDir() {
        #expect(StatusLineRelay.projectDir(fromPayload: data(#"{"workspace":{"project_dir":"/a","current_dir":"/a/b"},"cwd":"/c"}"#)) == "/a")
        #expect(StatusLineRelay.projectDir(fromPayload: data(#"{"cwd":"/c"}"#)) == "/c")
        #expect(StatusLineRelay.projectDir(fromPayload: data(#"{"cwd":"relativa"}"#)) == nil)
        #expect(StatusLineRelay.projectDir(fromPayload: data("roto")) == nil)
    }

    @Test("El evento StatusLine trae el porcentaje de Claude Code")
    func parse() {
        let e = HookEvent.parse(event: "StatusLine", payload: data(#"{"context_window":{"used_percentage":28.4,"context_window_size":1000000}}"#))
        #expect(e == .statusLine(usedPercentage: 28.4))
        #expect(HookEvent.parse(event: "StatusLine", payload: data(#"{"context_window":{"used_percentage":null}}"#)) == .statusLine(usedPercentage: nil))
        #expect(HookEvent.parse(event: "StatusLine", payload: data(#"{"context_window":{"used_percentage":140}}"#)) == .statusLine(usedPercentage: 100))
        #expect(HookEvent.parse(event: "StatusLine", payload: data(#"{"context_window":{"used_percentage":true}}"#)) == .statusLine(usedPercentage: nil))
        #expect(HookEvent.parse(event: "StatusLine", payload: data("{roto")) == .statusLine(usedPercentage: nil))
    }

    @Test("La statusline no cambia el estado de la sesión")
    func statusUnchanged() {
        let now = Date()
        let states: [SessionStatus] = [.notStarted, .idle(since: now), .working(since: now, activity: "Bash"),
                                       .waiting(message: "permiso"), .claudeExited]
        for state in states {
            #expect(state.reduce(.statusLine(usedPercentage: 30), now: now) == state)
        }
    }

    @Test("El medidor usa el % de Claude Code, truncado como la statusline")
    func gauge() {
        let gauge = ContextGauge(context: 113_887, window: 1_000_000, reportedPercent: 28.9)
        #expect(gauge.percent == 28)
        #expect(ContextGauge(context: 113_887, window: 1_000_000).percent == 11)
        #expect(ContextGauge(context: 0, reportedPercent: 72).level == .warning)
    }

    @Test("Los ajustes de sesión llevan la statusline de Taller con lo del usuario")
    func settings() {
        let user = StatusLineRelay.Config(command: "atenea statusline", padding: 2, refreshInterval: 60)
        let line = ClaudeSettings.tallerHooks(hookPath: "/x/taller-hook", userStatusLine: user)["statusLine"] as? [String: Any]
        #expect(line?["type"] as? String == "command")
        #expect(line?["command"] as? String == "'/x/taller-hook' StatusLine")
        #expect(line?["padding"] as? Int == 2)
        #expect(line?["refreshInterval"] as? Int == 60)
        let bare = ClaudeSettings.tallerHooks(hookPath: "/x/taller-hook")["statusLine"] as? [String: Any]
        #expect(bare?["padding"] == nil && bare?["refreshInterval"] == nil)
    }
}
