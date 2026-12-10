import Foundation
import Darwin
import TallerCore

// Reenvía el JSON del hook de Claude Code a la app Taller por socket Unix.
// Nunca debe romper ni retrasar a Claude Code: sale con 0 pase lo que pase y en menos de 1 s.
//
// Con `StatusLine` hace de statusline (`StatusLineRelay`): reenvía el JSON con un plazo corto y
// después ejecuta la statusline del usuario con ese JSON; su salida y su código pasan tal cual.

let start = Date()
/// Presupuesto total del reenvío; todos los timeouts se calculan a partir de lo que queda.
let deadline = start.addingTimeInterval(0.8)
let stdinSlice: TimeInterval = 0.35
let maxStdin = 1_048_576

func remainingMs(_ deadline: Date) -> Int32 { Int32(max(0, deadline.timeIntervalSinceNow * 1000)) }

func readStdin() -> Data {
    guard isatty(STDIN_FILENO) == 0 else { return Data() }
    let stdinDeadline = min(deadline, Date().addingTimeInterval(stdinSlice))
    return UnixSocket.readAll(fd: STDIN_FILENO, maxBytes: maxStdin, deadline: stdinDeadline)
}

func forward(event: String, payload: Data, deadline: Date) {
    let env = ProcessInfo.processInfo.environment
    guard let idString = env["TALLER_SESSION_ID"], let sessionID = UUID(uuidString: idString),
          let socketPath = env["TALLER_SOCKET"], !socketPath.isEmpty else { return }

    guard let fd = UnixSocket.connect(path: socketPath, timeoutMs: min(500, remainingMs(deadline))) else { return }
    defer { close(fd) }

    let envelope = HookEnvelope(tallerSessionID: sessionID, event: event, payload: payload)
    guard let message = try? JSONEncoder().encode(envelope) else { return }
    guard UnixSocket.writeAll(fd: fd, data: message, deadline: deadline) else { return }
    shutdown(fd, SHUT_WR)
}

/// Ejecuta la statusline del usuario con `payload` en stdin; devuelve su código de salida.
func runUserStatusLine(payload: Data) -> Int32 {
    let projectDir = StatusLineRelay.projectDir(fromPayload: payload)
        ?? FileManager.default.currentDirectoryPath
    guard let config = StatusLineRelay.userConfig(projectDir: projectDir, home: NSHomeDirectory()) else { return 0 }
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/bin/sh")
    process.arguments = ["-c", config.command]
    let input = Pipe()
    process.standardInput = input
    process.standardOutput = FileHandle.standardOutput
    process.standardError = FileHandle.standardError
    do {
        try process.run()
    } catch {
        return 0
    }
    // Si la statusline no lee stdin, escribir no debe matar a este proceso.
    signal(SIGPIPE, SIG_IGN)
    try? input.fileHandleForWriting.write(contentsOf: payload)
    try? input.fileHandleForWriting.close()
    process.waitUntilExit()
    return process.terminationStatus
}

let args = CommandLine.arguments
guard args.count >= 2, !args[1].isEmpty else { exit(0) }
let event = args[1]
// stdin antes de conectar: la app lee las conexiones de una en una, y una conexión abierta
// mientras aquí se espera a stdin haría esperar a los hooks de las demás sesiones. Claude
// Code escribe el JSON entero al lanzar el hook, así que esto no retrasa nada.
let payload = readStdin()

if event == StatusLineRelay.event {
    // Plazo corto: la statusline se repinta a menudo y no debe esperar a la app.
    forward(event: event, payload: payload, deadline: min(deadline, Date().addingTimeInterval(0.3)))
    exit(runUserStatusLine(payload: payload))
}

forward(event: event, payload: payload, deadline: deadline)
exit(0)
