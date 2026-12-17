import Foundation
import Testing
@testable import TallerCore

@Suite struct ShellIntegrationTests {
    let dir = "/Taller/zsh"
    let settings = "/Taller/claude-settings.json"

    // MARK: Entorno

    @Test func esZsh() {
        #expect(ShellIntegration.isZsh("/bin/zsh"))
        #expect(ShellIntegration.isZsh("/opt/homebrew/bin/zsh"))
        #expect(!ShellIntegration.isZsh("/bin/bash"))
        #expect(!ShellIntegration.isZsh("/usr/local/bin/fish"))
        #expect(!ShellIntegration.isZsh(nil))
        #expect(!ShellIntegration.isZsh(""))
    }

    @Test func conZshApuntaZDOTDIRATaller() {
        let env = ShellIntegration.environment(base: ["SHELL": "/bin/zsh"], directory: dir, settingsPath: settings)
        #expect(env["ZDOTDIR"] == dir)
        #expect(env["TALLER_USER_ZDOTDIR"] == "")
        #expect(env["TALLER_CLAUDE_SETTINGS"] == settings)
    }

    @Test func guardaElZDOTDIRDelUsuario() {
        let env = ShellIntegration.environment(base: ["SHELL": "/bin/zsh", "ZDOTDIR": "/Users/a/.config/zsh"],
                                               directory: dir, settingsPath: settings)
        #expect(env["ZDOTDIR"] == dir)
        #expect(env["TALLER_USER_ZDOTDIR"] == "/Users/a/.config/zsh")
    }

    @Test func tallerLanzadoDesdeTallerNoGuardaSuPropiaCarpeta() {
        let base = ["SHELL": "/bin/zsh", "ZDOTDIR": dir, "TALLER_USER_ZDOTDIR": "/Users/a/.config/zsh"]
        let env = ShellIntegration.environment(base: base, directory: dir, settingsPath: settings)
        #expect(env["TALLER_USER_ZDOTDIR"] == "/Users/a/.config/zsh")
    }

    @Test func sinZshNoTocaZDOTDIR() {
        let env = ShellIntegration.environment(base: ["SHELL": "/bin/bash", "ZDOTDIR": "/x"],
                                               directory: dir, settingsPath: settings)
        #expect(env["ZDOTDIR"] == nil)
        #expect(env["TALLER_USER_ZDOTDIR"] == nil)
        #expect(env["TALLER_CLAUDE_SETTINGS"] == settings)
    }

    @Test func hayUnFicheroPorCadaArranqueYSoloElZshrcDefineClaude() {
        let files = ShellIntegration.files()
        #expect(Set(files.keys) == Set([".zshenv", ".zprofile", ".zshrc", ".zlogin", ".zlogout"]))
        for (name, content) in files {
            #expect(content.contains("source $ZDOTDIR/\(name)"))
            #expect(content.contains("claude()") == (name == ".zshrc"))
        }
    }

    // MARK: zsh de verdad

    /// Arranca zsh como lo hace la terminal (`-l -i -c`) con un HOME y un PATH de prueba, donde
    /// `claude` es un script que imprime sus argumentos. Devuelve la salida estándar.
    private func runZsh(_ command: String, setUp: (_ home: URL) throws -> Void = { _ in },
                        userZdotdir: String = "") throws -> String {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("taller-zsh-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let home = root.appendingPathComponent("home")
        let taller = root.appendingPathComponent("taller")
        let bin = root.appendingPathComponent("bin")
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
        try ShellIntegration.install(in: taller)
        let settingsFile = root.appendingPathComponent("settings.json")
        try Data("{}".utf8).write(to: settingsFile)
        let fake = bin.appendingPathComponent("claude")
        try Data("#!/bin/sh\necho \"claude-args:$*\"\n".utf8).write(to: fake)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: fake.path)
        try setUp(home)

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/zsh")
        process.arguments = ["-l", "-i", "-c", command]
        process.currentDirectoryURL = home
        let base = ["SHELL": "/bin/zsh", "HOME": home.path, "PATH": "\(bin.path):/usr/bin:/bin",
                    "ZDOTDIR": userZdotdir]
        var env = base.filter { !$0.value.isEmpty }
        env.merge(ShellIntegration.environment(base: base, directory: taller.path, settingsPath: settingsFile.path)) { _, new in new }
        process.environment = env
        let out = Pipe()
        process.standardOutput = out
        process.standardError = FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice
        try process.run()
        let data = out.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return String(decoding: data, as: UTF8.self)
            .replacingOccurrences(of: settingsFile.path, with: "<settings>")
            .replacingOccurrences(of: taller.path, with: "<taller>")
            .replacingOccurrences(of: home.path, with: "<home>")
    }

    private func write(_ text: String, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }

    @Test func claudeLlevaLosSettingsDeTaller() throws {
        let out = try runZsh("claude --model opus 'hola mundo'; claude mcp list")
        #expect(out.contains("claude-args:--settings <settings> --model opus hola mundo"))
        #expect(out.contains("claude-args:--settings <settings> mcp list"))
    }

    @Test func conSettingsPropiosNoAnadeLosDeTaller() throws {
        let out = try runZsh("claude --settings /x.json; claude --settings=/y.json")
        #expect(out.contains("claude-args:--settings /x.json\n"))
        #expect(out.contains("claude-args:--settings=/y.json\n"))
        #expect(!out.contains("<settings>"))
    }

    @Test func dentroDeClaudeCodeNoAnadeLosSettings() throws {
        // La herramienta Bash de Claude Code hereda la función; un `claude -p` desde ella no debe
        // mandar hooks a la sesión de Taller.
        let out = try runZsh("CLAUDECODE=1 claude -p hola")
        #expect(out.contains("claude-args:-p hola\n"))
    }

    @Test func cargaLosFicherosDelUsuarioEnOrdenYConSuZDOTDIR() throws {
        let out = try runZsh("print -r -- \"fin:$ZDOTDIR\"", setUp: { home in
            for name in [".zshenv", ".zprofile", ".zshrc", ".zlogin"] {
                try write("print -r -- \"\(name):$ZDOTDIR\"\n", to: home.appendingPathComponent(name))
            }
        })
        let lines = out.split(separator: "\n").map(String.init)
        #expect(lines == [".zshenv:<home>", ".zprofile:<home>", ".zshrc:<home>", ".zlogin:<home>", "fin:<taller>"])
    }

    @Test func siguiendoElZDOTDIRQueFijaElZshenvDelUsuario() throws {
        let out = try runZsh("claude", setUp: { home in
            try write("ZDOTDIR=$HOME/.config/zsh\n", to: home.appendingPathComponent(".zshenv"))
            try write("print -r -- \"zshrc:$ZDOTDIR\"\n", to: home.appendingPathComponent(".config/zsh/.zshrc"))
        })
        #expect(out.contains("zshrc:<home>/.config/zsh"))
        #expect(out.contains("claude-args:--settings <settings>"))
    }

    @Test func respetaUnaFuncionClaudeDelUsuario() throws {
        let out = try runZsh("claude x", setUp: { home in
            try write("claude() { print -r -- propia:$* }\n", to: home.appendingPathComponent(".zshrc"))
        })
        #expect(out.contains("propia:x"))
        #expect(!out.contains("claude-args"))
    }

    @Test func elHistorialSigueEnLaCarpetaDelUsuario() throws {
        // macOS fija HISTFILE en /etc/zshrc con el ZDOTDIR del momento (el de Taller).
        let out = try runZsh("print -r -- \"hist:$HISTFILE\"")
        #expect(out.contains("hist:<home>/.zsh_history"))
    }

    @Test func lasShellsHijasTambienLlevanLaFuncion() throws {
        // Como el `exec "$SHELL" -l` que sigue a Claude Code en la orden de lanzamiento.
        let out = try runZsh("/bin/zsh -l -i -c 'claude hija'")
        #expect(out.contains("claude-args:--settings <settings> hija"))
    }
}

@Suite struct HostedClaudeTests {
    @Test func unaTerminalAlojaAClaudeEntreSessionStartYSessionEnd() {
        var hosting = false
        hosting = HostedClaude.reduce(hosting, kind: .terminal, event: .sessionStart(claudeSessionID: "a"))
        #expect(hosting)
        hosting = HostedClaude.reduce(hosting, kind: .terminal, event: .userPromptSubmit)
        #expect(hosting)
        hosting = HostedClaude.reduce(hosting, kind: .terminal, event: .stop)
        #expect(hosting)
        hosting = HostedClaude.reduce(hosting, kind: .terminal, event: .processExited)
        #expect(!hosting)
    }

    @Test func unEventoTardioNoLaVuelveAAbrir() {
        #expect(!HostedClaude.reduce(false, kind: .terminal, event: .statusLine(usedPercentage: 12)))
        #expect(!HostedClaude.reduce(false, kind: .terminal, event: .stop))
    }

    @Test func unaSesionDeClaudeNuncaAloja() {
        #expect(!HostedClaude.reduce(false, kind: .claude, event: .sessionStart(claudeSessionID: nil)))
        #expect(!HostedClaude.reduce(true, kind: .claude, event: .stop))
    }

    @Test func tipoEfectivo() {
        #expect(HostedClaude.effectiveKind(.terminal, hosting: true) == .claude)
        #expect(HostedClaude.effectiveKind(.terminal, hosting: false) == .terminal)
        #expect(HostedClaude.effectiveKind(.claude, hosting: false) == .claude)
    }

    @Test func llevaElIconoDeClaudeSoloConClaudeAbierto() {
        let now = Date()
        for status: SessionStatus in [.idle(since: now), .working(since: now, activity: "Pensando"),
                                      .waiting(message: "Permiso")] {
            #expect(HostedClaude.showsClaudeIcon(kind: .claude, status: status))
            // Una terminal con Claude dentro tiene tipo efectivo `.claude`; sin él, nunca.
            #expect(!HostedClaude.showsClaudeIcon(kind: .terminal, status: status))
        }
        #expect(!HostedClaude.showsClaudeIcon(kind: .claude, status: .notStarted))
        #expect(!HostedClaude.showsClaudeIcon(kind: .claude, status: .claudeExited))
    }

    // MARK: Carpeta de la shell (OSC 7)

    @Test func zshrcAvisaDeLaCarpeta() throws {
        let files = ShellIntegration.files()
        // Antes de cada prompt, no en `chpwd`: un `(cd sub && make)` dispara `chpwd` en el
        // subshell sin que la shell se mueva; `precmd` solo corre en la shell que muestra el prompt
        // (y vuelve a avisar al salir de una zsh anidada).
        let zshrc = try #require(files[".zshrc"])
        #expect(zshrc.contains("add-zsh-hook precmd __taller_osc7"))
        #expect(!zshrc.contains("chpwd"))
        #expect(try #require(files[".zshenv"]).contains("__taller_osc7") == false)
    }

    /// Lanza zsh de verdad: la ruta, con caracteres que hay que codificar, vuelve tal cual.
    @Test(.enabled(if: FileManager.default.isExecutableFile(atPath: "/bin/zsh")))
    func osc7DecodificaRutasRaras() throws {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let folder = base.appendingPathComponent("a b/ñ%'x")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: base) }

        // La función solo avisa con una terminal delante: aquí la salida es una tubería, así que
        // se prueba su cuerpo sin esa comprobación.
        let script = ShellIntegration.directoryReporter
            .filter { !$0.contains("[[ -t 1 ]]") }
            .joined(separator: "\n")
            + "\ncd " + ShellQuote.quote(folder.path) + "\n__taller_osc7\n"
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/zsh")
        process.arguments = ["-f", "-c", script]
        // Como en una terminal de verdad: con locale UTF-8, los caracteres multibyte van byte a byte.
        process.environment = ["LANG": "en_US.UTF-8", "PATH": "/usr/bin:/bin"]
        let pipe = Pipe()
        process.standardOutput = pipe
        try process.run()
        process.waitUntilExit()
        let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)

        let last = try #require(output.components(separatedBy: "\u{1B}]7;").last)
        let value = try #require(last.components(separatedBy: "\u{07}").first)
        let reported = TerminalLink.shellDirectory(reported: value, hostName: ProcessInfo.processInfo.hostName)
        #expect(reported == .local(folder.resolvingSymlinksInPath().path))
    }
}
