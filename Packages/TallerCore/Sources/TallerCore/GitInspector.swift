import Foundation

/// Rama actual y cambios sin confirmar (respecto a HEAD) de un repositorio.
public struct GitInfo: Equatable, Sendable {
    public let branch: String
    public let files: Int
    public let added: Int
    public let deleted: Int
    /// Commits por subir y por bajar respecto a la rama remota; `nil` sin rama remota.
    public let ahead: Int?
    public let behind: Int?
    /// La carpeta es un worktree enlazado (`git worktree add`), no el repo principal.
    public let isLinkedWorktree: Bool
    /// Carpeta `.git` común del repo (la misma para el repo principal y sus worktrees): la clave
    /// para agrupar sesiones por repositorio. `nil` si no se pudo averiguar.
    public let commonDir: String?
    /// Ficheros con cambios respecto a HEAD, en rutas absolutas normalizadas
    /// (`ParsedHook.normalizedPath`). Sin los nuevos sin seguimiento. `nil` si no se supo.
    public let changedPaths: Set<String>?

    public init(branch: String, files: Int, added: Int, deleted: Int,
                ahead: Int? = nil, behind: Int? = nil, isLinkedWorktree: Bool = false,
                commonDir: String? = nil, changedPaths: Set<String>? = nil) {
        self.branch = branch
        self.files = files
        self.added = added
        self.deleted = deleted
        self.ahead = ahead
        self.behind = behind
        self.isLinkedWorktree = isLinkedWorktree
        self.commonDir = commonDir
        self.changedPaths = changedPaths
    }
}

/// Resultado de inspeccionar una carpeta con git.
public enum GitInspection: Equatable, Sendable {
    case repo(GitInfo)
    /// git dice que la carpeta no es un repositorio.
    case notRepo
    /// git excedió el tiempo o falló a medias: no se sabe nada nuevo.
    case unavailable

    /// Qué `GitInfo` mostrar tras este resultado: si no hay dato nuevo, se conserva el anterior.
    public func applied(to previous: GitInfo?) -> GitInfo? {
        switch self {
        case .repo(let info): info
        case .notRepo: nil
        case .unavailable: previous
        }
    }
}

public enum GitInspector {
    /// Tiempo máximo por invocación de git.
    static let timeout: TimeInterval = 3

    /// Interpreta `git diff --numstat -z --no-renames`: "añadidas<tab>borradas<tab>ruta\0" por
    /// fichero (un binario lleva `-` y cuenta como fichero sin líneas). Las rutas son relativas a
    /// la raíz del repo y se devuelven absolutas sobre `root`, que ya viene normalizada.
    public static func parseNumstat(_ s: String, root: String)
        -> (files: Int, added: Int, deleted: Int, paths: Set<String>) {
        var added = 0, deleted = 0
        var paths: Set<String> = []
        for record in s.split(separator: "\0", omittingEmptySubsequences: true) {
            let fields = record.split(separator: "\t", maxSplits: 2, omittingEmptySubsequences: false)
            guard fields.count == 3, !fields[2].isEmpty else { continue }
            added += Int(fields[0]) ?? 0
            deleted += Int(fields[1]) ?? 0
            paths.insert((root as NSString).appendingPathComponent(String(fields[2])))
        }
        return (paths.count, added, deleted, paths)
    }

    /// De la salida de `git rev-parse --git-dir --git-common-dir --show-toplevel`, la raíz del
    /// árbol de trabajo normalizada. `nil` sin tercera línea (repo desnudo o salida rara).
    public static func toplevel(revParseOutput s: String, in path: String) -> String? {
        let lines = s.split(whereSeparator: \.isNewline).map(String.init)
        guard lines.count >= 3 else { return nil }
        return ParsedHook.normalizedPath(absolute(lines[2], in: path))
    }

    /// Interpreta `git rev-list --left-right --count @{upstream}...HEAD`: "por bajar<tab>por subir".
    public static func parseAheadBehind(_ s: String) -> (ahead: Int, behind: Int)? {
        let parts = s.split(whereSeparator: \.isWhitespace).compactMap { Int($0) }
        guard parts.count == 2 else { return nil }
        return (parts[1], parts[0])
    }

    /// Interpreta `git rev-parse --git-dir --git-common-dir`: dos rutas distintas indican un
    /// worktree enlazado. Las relativas se resuelven respecto a la carpeta del repo.
    public static func isLinkedWorktree(revParseOutput s: String, in path: String) -> Bool {
        let lines = s.split(whereSeparator: \.isNewline).map(String.init)
        guard lines.count >= 2 else { return false }
        return absolute(lines[0], in: path) != absolute(lines[1], in: path)
    }

    /// Ruta absoluta, estandarizada y con enlaces resueltos; las relativas, respecto a `path`.
    private static func absolute(_ p: String, in path: String) -> String {
        let url = p.hasPrefix("/") ? URL(fileURLWithPath: p) : URL(fileURLWithPath: path).appendingPathComponent(p)
        return url.standardizedFileURL.resolvingSymlinksInPath().path
    }

    /// De la salida de `git rev-parse --git-dir --git-common-dir`, la segunda línea como ruta
    /// absoluta. `nil` si la salida no tiene dos líneas.
    public static func commonDir(revParseOutput s: String, in path: String) -> String? {
        let lines = s.split(whereSeparator: \.isNewline).map(String.init)
        guard lines.count >= 2 else { return nil }
        return absolute(lines[1], in: path)
    }

    /// Clave del repo en `url` (su `.git` común), igual para el repo y sus worktrees. `nil` si no
    /// es un repo o git falla. Ejecuta git fuera del pool cooperativo.
    public static func repoKey(at url: URL) async -> String? {
        await repoIdentity(at: url.path)?.key
    }

    /// Clave del repo en `path` (como `repoKey(at:)`) y si la carpeta es un worktree enlazado, con
    /// una sola llamada a git. `nil` si no es un repo o git falla. Ejecuta git fuera del pool
    /// cooperativo.
    public static func repoIdentity(at path: String) async -> (key: String, isLinkedWorktree: Bool)? {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                guard case .ok(let out) = runGit(["-C", path, "rev-parse", "--git-dir", "--git-common-dir"]),
                      let key = commonDir(revParseOutput: out, in: path) else {
                    continuation.resume(returning: nil)
                    return
                }
                continuation.resume(returning: (key, isLinkedWorktree(revParseOutput: out, in: path)))
            }
        }
    }

    /// Rama y contadores del repo en `url`, distinguiendo "no es repo" de "no se pudo saber"
    /// (tiempo excedido). Ejecuta git fuera del pool cooperativo.
    public static func check(at url: URL) async -> GitInspection {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                continuation.resume(returning: inspectSync(at: url))
            }
        }
    }

    /// Como `check(at:)`, pero `nil` tanto si no es un repo como si git falla o excede el tiempo.
    public static func inspect(at url: URL) async -> GitInfo? {
        if case .repo(let info) = await check(at: url) { return info }
        return nil
    }

    // MARK: - Implementación

    enum GitResult {
        case ok(String)
        case failed      // código de salida != 0
        case timedOut    // se excedió el tiempo
    }

    private static func inspectSync(at url: URL) -> GitInspection {
        let path = url.path
        var branch: String
        var hasCommits = true

        switch runGit(["-C", path, "rev-parse", "--abbrev-ref", "HEAD"]) {
        case .timedOut:
            return .unavailable
        case .ok(let out):
            branch = out
        case .failed:
            // Repo sin commits (o no repo): symbolic-ref distingue ambos casos.
            switch runGit(["-C", path, "symbolic-ref", "--short", "HEAD"]) {
            case .ok(let out) where !out.isEmpty:
                branch = out
                hasCommits = false
            case .timedOut:
                return .unavailable
            default:
                return .notRepo
            }
        }

        if branch == "HEAD" {
            switch runGit(["-C", path, "rev-parse", "--short", "HEAD"]) {
            case .ok(let sha) where !sha.isEmpty: branch = sha
            case .timedOut: return .unavailable
            default: break
            }
        }

        var linked = false
        var common: String?
        var root: String?
        if case .ok(let out) = runGit(["-C", path, "rev-parse", "--git-dir", "--git-common-dir", "--show-toplevel"]) {
            linked = isLinkedWorktree(revParseOutput: out, in: path)
            common = commonDir(revParseOutput: out, in: path)
            root = toplevel(revParseOutput: out, in: path)
        }

        guard hasCommits else {
            return .repo(GitInfo(branch: branch, files: 0, added: 0, deleted: 0, isLinkedWorktree: linked,
                                 commonDir: common))
        }

        // Sin rama remota git falla: se queda en `nil` y no se muestra nada.
        var counts: (ahead: Int, behind: Int)?
        if case .ok(let out) = runGit(["-C", path, "rev-list", "--left-right", "--count", "@{upstream}...HEAD"]) {
            counts = parseAheadBehind(out)
        }

        // `--numstat -z` en vez de `--shortstat`: mismos totales y, además, qué ficheros (rutas sin
        // comillas aunque lleven espacios o tildes). `--no-renames`: una ruta por fichero.
        switch runGit(["-C", path, "diff", "--numstat", "-z", "--no-renames", "HEAD"]) {
        case .ok(let out):
            let stat = parseNumstat(out, root: root ?? path)
            return .repo(GitInfo(branch: branch, files: stat.files, added: stat.added, deleted: stat.deleted,
                                 ahead: counts?.ahead, behind: counts?.behind, isLinkedWorktree: linked,
                                 commonDir: common,
                                 changedPaths: root == nil ? nil : stat.paths))
        case .failed, .timedOut:
            // Es un repo (HEAD resolvió) pero el diff no salió: no hay dato nuevo.
            return .unavailable
        }
    }

    /// Entorno para git: sin las variables que redirigen el repo y con salida estable.
    static func makeEnvironment(from base: [String: String]) -> [String: String] {
        var env = base
        for key in ["GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE", "GIT_CEILING_DIRECTORIES"] {
            env.removeValue(forKey: key)
        }
        env["GIT_OPTIONAL_LOCKS"] = "0"
        env["LC_ALL"] = "C"
        return env
    }

    private static func runGit(_ arguments: [String], timeout: TimeInterval = GitInspector.timeout) -> GitResult {
        runGitCapturing(arguments, timeout: timeout).result
    }

    /// Ejecuta git y devuelve también su stderr (para explicar un fallo).
    static func runGitCapturing(_ arguments: [String], timeout: TimeInterval) -> (result: GitResult, stderr: String) {
        let (result, stderr) = runGitData(arguments, timeout: timeout)
        switch result {
        case .ok(let data):
            return (.ok(String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)), stderr)
        case .failed: return (.failed, stderr)
        case .timedOut: return (.timedOut, stderr)
        }
    }

    enum GitDataResult {
        case ok(Data)
        case failed
        case timedOut
    }

    /// Margen tras SIGTERM antes de recurrir a SIGKILL.
    private static let terminateGrace: TimeInterval = 0.5
    /// Margen tras SIGKILL para que el sistema recoja a git antes de dejar de esperarlo.
    private static let killGrace: TimeInterval = 1
    /// Cuánto se sigue leyendo cuando git ya ha terminado pero alguien retiene sus tuberías.
    ///
    /// Lo que escribió git ya está en el buffer de la tubería cuando termina y se lee al
    /// momento; este margen solo cubre a un descendiente que siga escribiendo justo entonces.
    /// Es corto a propósito: un proceso que git deja en segundo plano (un hook que arranca un
    /// servicio, por ejemplo) no es parte de la respuesta de git y no debe retener la llamada.
    private static let drainWindow: TimeInterval = 0.2

    /// Ejecuta git y devuelve su salida tal cual (sin recortar: hace falta para `-z`).
    ///
    /// Nunca espera más de `timeout` (más los márgenes de terminación): la salida se lee con
    /// `poll` en este mismo hilo, así que si un descendiente de git hereda las tuberías y las
    /// mantiene abiertas, la llamada vuelve igualmente con lo recogido hasta entonces.
    static func runGitData(_ arguments: [String], timeout: TimeInterval) -> (result: GitDataResult, stderr: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        process.arguments = arguments
        process.environment = makeEnvironment(from: ProcessInfo.processInfo.environment)
        let pipe = Pipe()
        let errorPipe = Pipe()
        process.standardOutput = pipe
        process.standardError = errorPipe
        process.standardInput = FileHandle.nullDevice

        // Aviso de que git ha terminado: al cerrarse el extremo de escritura, `poll` despierta.
        // Se cierra en vez de escribir para no arriesgar un SIGPIPE si ya nadie escucha.
        let exitPipe = Pipe()
        let exitWriter = exitPipe.fileHandleForWriting
        let exitFD = exitPipe.fileHandleForReading.fileDescriptor
        // Que ningún hijo lo herede: si no, un descendiente vivo taparía el aviso.
        _ = fcntl(exitFD, F_SETFD, FD_CLOEXEC)
        _ = fcntl(exitWriter.fileDescriptor, F_SETFD, FD_CLOEXEC)
        process.terminationHandler = { _ in try? exitWriter.close() }

        do { try process.run() } catch {
            process.terminationHandler = nil
            return (.failed, error.localizedDescription)
        }

        let outHandle = pipe.fileHandleForReading
        let errHandle = errorPipe.fileHandleForReading
        // Se cierran aquí pase lo que pase: no quedan descriptores ni hilos a la espera.
        defer {
            try? outHandle.close()
            try? errHandle.close()
            try? exitPipe.fileHandleForReading.close()
        }
        for fd in [outHandle.fileDescriptor, errHandle.fileDescriptor] {
            _ = fcntl(fd, F_SETFL, fcntl(fd, F_GETFL) | O_NONBLOCK)
        }

        func now() -> TimeInterval { ProcessInfo.processInfo.systemUptime }
        let deadline = now() + timeout
        var out = Data()
        var err = Data()
        var outOpen = true
        var errOpen = true
        var exitedAt: TimeInterval?      // git ha terminado
        var terminatedAt: TimeInterval?  // se le envió SIGTERM por exceder el tiempo
        var killed = false

        while true {
            let t = now()
            let wake: TimeInterval
            if let exitedAt {
                // git ya terminó: solo queda vaciar las tuberías, sin esperar a quien las retenga.
                if (!outOpen && !errOpen) || t >= exitedAt + drainWindow { break }
                wake = exitedAt + drainWindow
            } else if let sent = terminatedAt {
                if !killed {
                    if t >= sent + terminateGrace {
                        // git ignora SIGTERM.
                        if process.isRunning { kill(process.processIdentifier, SIGKILL) }
                        killed = true
                    }
                    wake = sent + terminateGrace
                } else {
                    // Ni con SIGKILL se ha recogido: no se espera más.
                    if t >= sent + terminateGrace + killGrace { break }
                    wake = sent + terminateGrace + killGrace
                }
            } else if t >= deadline {
                if process.isRunning { process.terminate() }
                terminatedAt = t
                wake = t + terminateGrace
            } else {
                wake = deadline
            }

            var fds = [pollfd(fd: exitedAt == nil ? exitFD : -1, events: Int16(POLLIN), revents: 0),
                       pollfd(fd: outOpen ? outHandle.fileDescriptor : -1, events: Int16(POLLIN), revents: 0),
                       pollfd(fd: errOpen ? errHandle.fileDescriptor : -1, events: Int16(POLLIN), revents: 0)]
            let waitMs = Int32(min(max((wake - now()) * 1000, 0).rounded(.up), 60_000))
            guard poll(&fds, nfds_t(fds.count), waitMs) > 0 else { continue }  // tiempo agotado o EINTR

            if fds[1].revents != 0, readAvailable(outHandle.fileDescriptor, into: &out) { outOpen = false }
            if fds[2].revents != 0, readAvailable(errHandle.fileDescriptor, into: &err) { errOpen = false }
            if fds[0].revents != 0 { exitedAt = now() }
        }
        // Última pasada: lo que git dejó escrito antes de terminar no se pierde por el reloj.
        if outOpen { _ = readAvailable(outHandle.fileDescriptor, into: &out) }
        if errOpen { _ = readAvailable(errHandle.fileDescriptor, into: &err) }

        let stderr = String(decoding: err, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        if terminatedAt != nil { return (.timedOut, stderr) }
        guard process.terminationStatus == 0 else { return (.failed, stderr) }
        return (.ok(out), stderr)
    }

    /// Lee de `fd` (no bloqueante) lo que haya disponible, con un tope por pasada para no quedar
    /// atrapado si alguien escribe sin parar. Devuelve `true` si la tubería ya no dará más
    /// (fin de fichero o error).
    private static func readAvailable(_ fd: Int32, into data: inout Data) -> Bool {
        var buffer = [UInt8](repeating: 0, count: 65_536)
        for _ in 0..<64 {
            let n = buffer.withUnsafeMutableBytes { read(fd, $0.baseAddress, $0.count) }
            if n > 0 {
                data.append(contentsOf: buffer[0..<n])
            } else if n == 0 {
                return true
            } else if errno != EINTR {
                return errno != EAGAIN
            }
        }
        return false
    }
}
