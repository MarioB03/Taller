# Aviso de choques Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Marcar en la barra lateral (y avisar una vez) cuando dos sesiones de Taller editan el mismo fichero.

**Architecture:** `taller-hook` ya reenvía `PreToolUse` con `tool_input`; `ParsedHook` saca la ruta editada normalizada. Un registro puro en `TallerCore` (`FileClaims`) guarda qué sesión tiene qué fichero y calcula choques. `GitInspector` pasa de `--shortstat` a `--numstat -z` (mismo número de procesos) para saber qué ficheros siguen cambiados y soltar los que ya no. La app conecta eventos y pinta una marca en `SessionRow`.

**Tech Stack:** Swift 6, SwiftUI, Swift Testing, paquete `Packages/TallerCore`.

**Spec:** `docs/superpowers/specs/2026-12-14-aviso-choques-design.md`

## Global Constraints

- Sin red, sin ajustes nuevos, sin escribir en `~/.claude`.
- Ningún proceso de git nuevo: los datos salen de las llamadas que ya hace `GitInspector.inspectSync`.
- Solo avisar: nunca bloquear ni retrasar el hook (canal de un solo sentido, sin cambios en `taller-hook`).
- Herramientas que cuentan: `Edit`, `MultiEdit`, `Write` (`file_path`) y `NotebookEdit` (`notebook_path`).
- UI con el estilo del proyecto: pocos colores, sin cajas con borde; color de la marca `Theme.attentionTitle` (el naranja que ya usa `●`).
- Textos: ayuda "`<fichero>` también lo editó <sesión>"; con más ficheros, "`<fichero>` y N más también los editó <sesión>". Menú: "Ir a <sesión>", "Nueva sesión en un worktree…". Aviso: título = nombre de la sesión, cuerpo = "<fichero> también lo editó <otra>".
- Nada de nombres de Mercadona en código, tests ni docs.
- Commits sin trailer de autoría de IA.

## Review Focus

- **Rutas con enlaces simbólicos** (`/tmp` vs `/private/tmp`, carpeta de proyectos enlazada): Claude Code y git pueden dar la ruta por caminos distintos; deben compararse iguales. Test en Task 1 y Task 2.
- **Nombres con espacios, tildes o comillas**: `--numstat` sin `-z` los entrecomilla y no casarían. Test en Task 2.
- **La misma sesión edita su fichero muchas veces**: no es choque consigo misma ni repite aviso. Test en Task 3.
- **Tres sesiones en el mismo fichero**: cada una ve a las otras dos; el aviso sale una vez por par. Test en Task 3.
- **Un refresco de git de una sesión no suelta ficheros de otra** ni un fichero que git nunca vio cambiado (nuevo sin seguimiento). Test en Task 3.

---

### Task 1: Ruta editada en `ParsedHook`

**Files:**
- Modify: `Packages/TallerCore/Sources/TallerCore/HookEvent.swift`
- Test: `Packages/TallerCore/Tests/TallerCoreTests/HookEventTests.swift`

**Interfaces:**
- Produces: `ParsedHook.editedFilePath: String?` — ruta absoluta normalizada solo en `PreToolUse` de las cuatro herramientas; `nil` en el resto. `public static func normalizedPath(_ path: String) -> String` en `ParsedHook` (`URL(fileURLWithPath:).standardizedFileURL.resolvingSymlinksInPath().path`), reutilizada en Task 2.

- [ ] **Step 1: Tests que fallan**

```swift
private func hook(_ event: String, _ json: String) -> ParsedHook {
    ParsedHook(HookEnvelope(tallerSessionID: UUID(), event: event, payload: Data(json.utf8)))
}

@Test func editedFilePathEnEdicion() {
    for tool in ["Edit", "MultiEdit", "Write"] {
        let h = hook("PreToolUse", #"{"tool_name":"\#(tool)","tool_input":{"file_path":"/a/b/../c/X.swift"}}"#)
        #expect(h.editedFilePath == "/a/c/X.swift")
    }
    let nb = hook("PreToolUse", #"{"tool_name":"NotebookEdit","tool_input":{"notebook_path":"/a/n.ipynb"}}"#)
    #expect(nb.editedFilePath == "/a/n.ipynb")
}

@Test func editedFilePathNilFueraDeEdicion() {
    #expect(hook("PreToolUse", #"{"tool_name":"Read","tool_input":{"file_path":"/a/X.swift"}}"#).editedFilePath == nil)
    #expect(hook("PostToolUse", #"{"tool_name":"Edit","tool_input":{"file_path":"/a/X.swift"}}"#).editedFilePath == nil)
    #expect(hook("PreToolUse", #"{"tool_name":"Edit","tool_input":{"file_path":"relativo.swift"}}"#).editedFilePath == nil)
}

@Test func editedFilePathResuelveEnlaces() {
    // /tmp es un enlace a /private/tmp en macOS.
    let h = hook("PreToolUse", #"{"tool_name":"Write","tool_input":{"file_path":"/tmp/x-choques.txt"}}"#)
    #expect(h.editedFilePath == "/private/tmp/x-choques.txt")
}
```

- [ ] **Step 2:** `swift test --package-path Packages/TallerCore --filter HookEventTests` → FAIL (`editedFilePath` no existe).
- [ ] **Step 3:** Añadir `editedFilePath` y `normalizedPath(_:)` a `ParsedHook`; se calcula en `init` (ya corre fuera del hilo principal). Rutas no absolutas → `nil`.
- [ ] **Step 4:** Mismo comando → PASS.
- [ ] **Step 5:** Commit `feat: ruta del fichero editado en el hook` con los dos ficheros.

### Task 2: Ficheros cambiados en `GitInfo`

**Files:**
- Modify: `Packages/TallerCore/Sources/TallerCore/GitInspector.swift`
- Test: `Packages/TallerCore/Tests/TallerCoreTests/GitInspectorTests.swift`

**Interfaces:**
- Consumes: `ParsedHook.normalizedPath(_:)`.
- Produces: `GitInfo.changedPaths: Set<String>?` (rutas absolutas normalizadas; `nil` si no se supo, p. ej. repo sin commits), nuevo parámetro de `init` con valor por defecto `nil`. `GitInspector.parseNumstat(_ s: String, root: String) -> (files: Int, added: Int, deleted: Int, paths: Set<String>)`. `GitInspector.toplevel(revParseOutput:in:) -> String?` (tercera línea).

- [ ] **Step 1: Tests que fallan**

```swift
@Test func numstatSumaYDaRutas() {
    let out = "10\t2\tSources/A.swift\u{0}-\t-\timg/logo.png\u{0}3\t0\tcon espacio ñ.md\u{0}"
    let r = GitInspector.parseNumstat(out, root: "/repo")
    #expect(r.files == 3 && r.added == 13 && r.deleted == 2)
    #expect(r.paths == ["/repo/Sources/A.swift", "/repo/img/logo.png", "/repo/con espacio ñ.md"])
}

@Test func numstatVacio() {
    let r = GitInspector.parseNumstat("", root: "/repo")
    #expect(r.files == 0 && r.paths.isEmpty)
}

@Test func toplevelEsLaTerceraLinea() {
    #expect(GitInspector.toplevel(revParseOutput: ".git\n.git\n/tmp/repo", in: "/tmp/repo") == "/private/tmp/repo")
    #expect(GitInspector.toplevel(revParseOutput: ".git\n.git", in: "/x") == nil)
}

@Test func commonDirConTresLineas() {
    #expect(GitInspector.isLinkedWorktree(revParseOutput: ".git\n.git\n/r", in: "/r") == false)
    #expect(GitInspector.commonDir(revParseOutput: "/r/.git\n/r/.git\n/r", in: "/r") == "/r/.git")
}
```

Más un test de integración en un repo temporal (como los que ya haya en el fichero; si no hay, `git init` en `FileManager.default.temporaryDirectory`, commit de `a.txt`, modificarlo) que comprueba `GitInspector.inspect(at:)` → `changedPaths == [<ruta normalizada de a.txt>]` y `files == 1`.

- [ ] **Step 2:** `swift test --package-path Packages/TallerCore --filter GitInspectorTests` → FAIL.
- [ ] **Step 3:** En `inspectSync`: `rev-parse --git-dir --git-common-dir --show-toplevel`; `isLinkedWorktree`/`commonDir` aceptan `>= 2` líneas (siguen sirviendo a `repoIdentity`, que pide dos). Sustituir `diff --shortstat HEAD` por `diff --numstat -z --no-renames HEAD`; `files/added/deleted` salen de `parseNumstat` (binarios `-` cuentan fichero y 0 líneas). Sin toplevel, `changedPaths = nil`. `parseShortstat` se queda si otro sitio lo usa (comprobar con grep); si no, se borra con sus tests.
- [ ] **Step 4:** Mismo comando → PASS; `swift test --package-path Packages/TallerCore` entero → PASS.
- [ ] **Step 5:** Commit `feat: git da los ficheros cambiados con numstat`.

### Task 3: Registro de ficheros por sesión (`FileClaims`)

**Files:**
- Create: `Packages/TallerCore/Sources/TallerCore/FileClaims.swift`
- Test: `Packages/TallerCore/Tests/TallerCoreTests/FileClaimsTests.swift`

**Interfaces:**
- Produces:
  - `public struct FileClash: Equatable, Hashable, Sendable { public let path: String; public let other: UUID }`
  - `public struct FileClaims: Equatable, Sendable` con:
    - `public struct ClashNotice: Equatable, Sendable { public let session: UUID; public let clash: FileClash }` y `public mutating func claim(_ path: String, by session: UUID) -> [ClashNotice]` — registra y devuelve los choques **nuevos que hay que avisar** (uno por par y fichero, desde el lado de `session`).
    - `public mutating func gitChanged(_ paths: Set<String>, for session: UUID)` — de los ficheros de `session`, marca como vistos los que están en `paths` y suelta los ya vistos que no están.
    - `public mutating func release(_ session: UUID)` — suelta todo lo de la sesión.
    - `public func clashes(for session: UUID) -> [FileClash]` — ordenado por `path`, luego por `other`.
  - Un par avisado deja de estarlo cuando una de las dos suelta el fichero (si vuelven a chocar, se avisa otra vez).

- [ ] **Step 1: Tests que fallan** (`a`, `b`, `c` = `UUID()`)

```swift
@Test func mismaSesionNoChoca() {
    var f = FileClaims()
    #expect(f.claim("/r/x", by: a).isEmpty)
    #expect(f.claim("/r/x", by: a).isEmpty)
    #expect(f.clashes(for: a).isEmpty)
}

@Test func dosSesionesChocanYSeAvisaUnaVez() {
    var f = FileClaims()
    _ = f.claim("/r/x", by: a)
    #expect(f.claim("/r/x", by: b) == [ClashNotice(session: b, clash: FileClash(path: "/r/x", other: a))])
    #expect(f.claim("/r/x", by: b).isEmpty)
    #expect(f.claim("/r/x", by: a).isEmpty)
    #expect(f.clashes(for: a) == [FileClash(path: "/r/x", other: b)])
    #expect(f.clashes(for: b) == [FileClash(path: "/r/x", other: a)])
}

@Test func tresSesiones() {
    var f = FileClaims()
    _ = f.claim("/r/x", by: a); _ = f.claim("/r/x", by: b)
    #expect(f.claim("/r/x", by: c).count == 2)
    #expect(Set(f.clashes(for: c).map(\.other)) == [a, b])
    #expect(f.clashes(for: a).count == 2)
}

@Test func gitSueltaSoloLoVistoYSoloDeEsaSesion() {
    var f = FileClaims()
    _ = f.claim("/r/x", by: a); _ = f.claim("/r/nuevo", by: a); _ = f.claim("/r/x", by: b)
    f.gitChanged(["/r/x"], for: a)
    f.gitChanged([], for: a)            // commit: x ya no sale; "nuevo" nunca salió
    #expect(f.clashes(for: b).isEmpty)  // a soltó x
    _ = f.claim("/r/nuevo", by: b)
    #expect(f.clashes(for: b) == [FileClash(path: "/r/nuevo", other: a)])
}

@Test func releaseYAvisoOtraVez() {
    var f = FileClaims()
    _ = f.claim("/r/x", by: a); _ = f.claim("/r/x", by: b)
    f.release(a)
    #expect(f.clashes(for: b).isEmpty)
    _ = f.claim("/r/x", by: a)
    #expect(f.clashes(for: b).count == 1)
    // tras soltar, el par vuelve a avisarse
}
```

(El último test comprueba también que ese `claim` devuelve un aviso.)

- [ ] **Step 2:** `swift test --package-path Packages/TallerCore --filter FileClaimsTests` → FAIL.
- [ ] **Step 3:** Implementar con `[UUID: [String: Bool]]` (fichero → visto por git) y `Set` de pares avisados `(path, min/max de UUID)`.
- [ ] **Step 4:** Mismo comando → PASS.
- [ ] **Step 5:** Commit `feat: registro de ficheros editados por sesión y choques`.

### Task 4: Conectar en la app y avisar

**Files:**
- Modify: `Taller/Model/AppModel.swift` (propiedad `var fileClaims = FileClaims()`; en `close(_:)`, `fileClaims.release(id)`)
- Modify: `Taller/Model/AppModel+Hooks.swift`
- Modify: `Taller/Model/AppModel+Monitoring.swift` (`refreshGit`)
- Modify: `Taller/Model/Notifier.swift`

**Interfaces:**
- Consumes: `ParsedHook.editedFilePath`, `GitInfo.changedPaths`, `FileClaims`.
- Produces: `AppModel.fileClaims` (observado por la UI); `Notifier.notifyClash(session: SessionModel, path: String, otherName: String)`.

- [ ] **Step 1:** En `handle(_:)`, caso `.preToolUse`: si `hook.editedFilePath` existe, `fileClaims.claim(path, by: id)`; por cada choque devuelto, `notifier.notifyClash` a la sesión del choque con el nombre de la otra (`displayName`). Soltar (`fileClaims.release(id)`) donde la conversación cambia: en el bloque de `transcriptPath` distinto y en `releaseHostedClaude`.
- [ ] **Step 2:** En `refreshGit`, caso `.repo(let info)`: si `info.changedPaths` no es `nil`, `fileClaims.gitChanged(paths, for: id)`.
- [ ] **Step 3:** `notifyClash`: respeta `Notifier.isEnabled` y la autorización como `notifyIfNeeded`; identificador `"\(session.id)-choque-\(path)"`; `userInfo` con `sessionID` para que el clic abra la sesión; título `session.displayName`; cuerpo `"\(nombre de fichero) también lo editó \(otherName)"`. Extraer el bloque de autorización y `add` de `notifyIfNeeded` a un `private func post(_ request:)` y usarlo en ambos.
- [ ] **Step 4:** `xcodegen generate && set -o pipefail; xcodebuild -project Taller.xcodeproj -scheme Taller build | tail -5` → `BUILD SUCCEEDED`.
- [ ] **Step 5:** Commit `feat: choques entre sesiones al editar y su aviso`.

### Task 5: Marca en la fila

**Files:**
- Modify: `Taller/UI/SessionRow.swift`
- Modify: `Packages/TallerCore/Sources/TallerCore/SessionText.swift`
- Test: `Packages/TallerCore/Tests/TallerCoreTests/SessionTextTests.swift`

**Interfaces:**
- Consumes: `model.fileClaims.clashes(for:)`, `actions.select(_:)`, `actions.newWorktree(from:)`.
- Produces: `SessionText.clashHelp(_ clashes: [FileClash], name: (UUID) -> String) -> String`.

- [ ] **Step 1: Test que falla**

```swift
@Test func ayudaDeChoque() {
    let a = UUID(), b = UUID()
    let name: (UUID) -> String = { $0 == a ? "ACME2 · 2" : "ACME2 · 3" }
    #expect(SessionText.clashHelp([FileClash(path: "/r/AppModel.swift", other: a)], name: name)
            == "AppModel.swift también lo editó ACME2 · 2")
    #expect(SessionText.clashHelp([FileClash(path: "/r/A.swift", other: a), FileClash(path: "/r/B.swift", other: a)], name: name)
            == "A.swift y 1 más también los editó ACME2 · 2")
    #expect(SessionText.clashHelp([FileClash(path: "/r/A.swift", other: a), FileClash(path: "/r/A.swift", other: b)], name: name)
            == "A.swift también lo editaron ACME2 · 2 y ACME2 · 3")
}
```

- [ ] **Step 2:** `swift test --package-path Packages/TallerCore --filter SessionTextTests` → FAIL.
- [ ] **Step 3:** Implementar `clashHelp` (otras sesiones en orden de aparición; "y" entre las dos últimas). En `SessionRow`, antes de `gitMarks`, si hay choques: `Image(systemName: "exclamationmark.triangle.fill")` a `Theme.mono(11)` en `Theme.attentionTitle`, `.help(clashHelp)` y `Menu`/`contextMenu` con "Ir a <otra>" por cada otra sesión (`actions.select`) y "Nueva sesión en un worktree…" (`actions.newWorktree(from: session.id)`, solo con `session.git != nil`). Añadir la línea de ayuda también a `helpText`.
- [ ] **Step 4:** Tests → PASS; build como en Task 4 → `BUILD SUCCEEDED`.
- [ ] **Step 5:** README: entrada `<details>` en "Git" ("Aviso de choques") con la regla de cuándo se marca, cuándo se quita y que no ve `Bash` ni editores externos; añadir el recorrido a `docs/checklist-manual.md` (dos sesiones en la misma carpeta, editar el mismo fichero, ver marca y aviso, commit y ver que se quita; worktree no marca). Commit `feat: marca de choque en la fila y docs`.
