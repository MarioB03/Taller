# Las terminales siguen su `cd` — plan de implementación

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Que las sesiones de terminal sigan la carpeta real de su shell (grupo, nombre y carpeta al reabrir) y que su barra superior lleve una ruta que hace el `cd` por el usuario.

**Architecture:** zsh avisa de cada `cd` con OSC 7 desde el `.zshrc` generado por Taller (`ShellIntegration`). `TerminalSession` reenvía la carpeta a `AppModel`, que actualiza el registro, el nombre y el proyecto (vía `refreshGit`). La `PathBar` de la barra lateral se reutiliza en `SessionToolbar`, con un cargador de menús compartido; elegir carpeta manda `Ctrl-U` + `cd -- '<ruta>'` + ↵ solo si la shell está sola en primer plano.

**Tech Stack:** Swift 6, SwiftUI, SwiftTerm, zsh, Swift Testing.

**Spec:** `docs/superpowers/specs/2026-12-17-terminal-sigue-cd-design.md`

## Global Constraints

- Solo sesiones con `record.kind == .terminal` y sin `hostsClaude`. Las de Claude no cambian.
- Nunca se mandan teclas si `shellIsInForeground != true` en el momento de mandarlas.
- Lecturas de carpetas fuera del hilo principal; listar madres sin mirar `.git` (`ProjectFolders.list(in:detectRepos: false)`), como ya hace la barra lateral.
- Lógica decidible sin pantalla, en `TallerCore` con tests; `Taller/` sin tests, se prueba a mano.
- Sin red. Solo se toca el `.zshrc` generado por Taller.
- Commits con prefijo y **sin** trailer de coautoría. Ediciones con Edit/Write, no con scripts.

## Review Focus

1. Ruta con espacios, acentos, `%` o comillas simples: OSC 7 la decodifica igual y el `cd` mandado entra en ella.
2. `cd` dentro de un repo a una subcarpeta del mismo repo: la sesión sigue en el mismo proyecto (clave por `commonDir`), solo cambia el nombre.
3. `ssh` desde la terminal (OSC 7 remoto) o `cd` a una carpeta que luego se borra: no se mueve a algo que no existe en esta máquina.
4. Terminal con un `claude` a mano dentro, o con vim abierto: ni sigue el `cd` (Claude) ni acepta la ruta (ocupada).
5. Dos sesiones de terminal en la misma carpeta y una hace `cd`: los nombres `· 2` se recalculan bien.

---

### Task 1: OSC 7 en el `.zshrc` de Taller y orden de `cd`

**Files:**
- Modify: `Packages/TallerCore/Sources/TallerCore/ShellIntegration.swift`
- Create: `Packages/TallerCore/Sources/TallerCore/TerminalDirectory.swift`
- Test: `Packages/TallerCore/Tests/TallerCoreTests/ShellIntegrationTests.swift`, `Packages/TallerCore/Tests/TallerCoreTests/TerminalDirectoryTests.swift`

**Interfaces:**
- Produces:
  - `ShellIntegration.directoryReporter: [String]` — líneas que se añaden al final del `.zshrc` (después de `claudeFunction`).
  - `public enum TerminalDirectory`
  - `public static func cdKeystrokes(to path: String) -> String` — `"\u{15}" + "cd -- " + ShellQuote.quote(path) + "\r"`.
  - `public static func followedPath(current: String, reported: TerminalLink.ShellDirectory) -> String?` — la ruta normalizada (`SessionRegistry.normalize`) si es `.local` y su `ProjectFolders.folderKey` difiere de la de `current`; `nil` si es `.unknown`, `.remote` o la misma carpeta.

El script (algoritmo fijado; codifica todo salvo `[A-Za-z0-9/._~-]`):

```zsh
__taller_osc7() {
  emulate -L zsh
  local LC_ALL=C c url= i
  for (( i = 1; i <= ${#PWD}; i++ )); do
    c=${PWD[i]}
    if [[ $c == [A-Za-z0-9/._~-] ]]; then url+=$c; else url+=$(printf '%%%02X' "'$c"); fi
  done
  printf '\e]7;file://%s%s\a' "${HOST}" "$url"
}
autoload -Uz add-zsh-hook && add-zsh-hook chpwd __taller_osc7
__taller_osc7
```

- [ ] **Step 1: Tests que fallan**
  - `ShellIntegrationTests.zshrcAvisaDeLaCarpeta`: `ShellIntegration.files()[".zshrc"]` contiene `add-zsh-hook chpwd __taller_osc7`; `.zshenv` no.
  - `ShellIntegrationTests.osc7DecodificaRutasRaras` (solo si existe `/bin/zsh`): crea una carpeta temporal `a b/ñ%'x`, ejecuta `/bin/zsh -f -c "<directoryReporter unido por \n>; cd <ruta entrecomillada>"` capturando stdout; extrae el valor entre `\e]7;` y `\a` del **último** aviso; `TerminalLink.shellDirectory(reported:hostName: ProcessInfo.processInfo.hostName)` es `.local(<ruta resuelta con resolvingSymlinksInPath>)` (comparar con la ruta resuelta: `/var` → `/private/var`).
  - `TerminalDirectoryTests.cdBorraLoEscritoYEntrecomilla`: `cdKeystrokes(to: "/tmp/it's")` == `"\u{15}cd -- '/tmp/it'\\''s'\r"`.
  - `TerminalDirectoryTests.sigueSoloCarpetasLocalesNuevas`: `.local("/tmp/x")` desde `/tmp` → `"/tmp/x"`; `.local("/tmp/")` desde `/tmp` → `nil`; `.remote` → `nil`; `.unknown` → `nil`.
- [ ] **Step 2:** `swift test --package-path Packages/TallerCore --filter "ShellIntegration|TerminalDirectory"` → falla (no existen).
- [ ] **Step 3:** Implementar.
- [ ] **Step 4:** El mismo comando → PASS.
- [ ] **Step 5:** Commit `feat: zsh avisa a Taller de cada cd (OSC 7)`.

---

### Task 2: La sesión de terminal sigue el `cd`

**Files:**
- Modify: `Taller/Model/SessionModel.swift` — `record` pasa de `let` a `var` (solo lo cambia `AppModel`).
- Modify: `Taller/Terminal/TerminalSession.swift` — `var onDirectoryChange: ((TerminalLink.ShellDirectory) -> Void)?`, llamado en `shellDirectoryReported` cuando cambia.
- Modify: `Taller/Model/AppModel.swift` — al montar la terminal principal (donde se fija `onProcessExit`, ~línea 761) se engancha `onDirectoryChange` a `terminalDirectoryChanged(_:for:)`; al soltarla (~604) se pone a `nil`.
- Modify: `Taller/Model/AppModel+Terminal.swift` — `func terminalDirectoryChanged(_ reported: TerminalLink.ShellDirectory, for id: UUID)`.
- Modify: `docs/checklist-manual.md`

**Interfaces:**
- Consumes: `TerminalDirectory.followedPath(current:reported:)` (Task 1); `registry.update(id:_:)`; `refreshNames()` (hacerlo `fileprivate`→ interno si hace falta); `refreshGit(_:)`; `save()`.

`terminalDirectoryChanged`: sale si la sesión no existe, `record.kind != .terminal`, `hostsClaude`, o `followedPath` da `nil` o una carpeta que no existe en disco. Si no: `registry.update(id:) { $0.path = new }`, `s.record` = el registro nuevo, `s.terminal?.terminalView.sessionDirectory = new` (o lo que use hoy para fijarla), `refreshNames()`, `save()`, `refreshGit(id)`. No toca `projectKey` a mano: `refreshGit` la recalcula y recoloca.

- [ ] **Step 1:** Implementar.
- [ ] **Step 2:** `xcodebuild -project Taller.xcodeproj -scheme Taller build` → BUILD SUCCEEDED.
- [ ] **Step 3:** Checklist: «Terminal en `~/Desarrollo`, `cd Taller`: la fila pasa al proyecto Taller y se llama Taller; `cd ..` vuelve. Cerrar y reabrir Taller: la terminal arranca en la última carpeta. Sesión de Claude: tras salir de Claude y hacer `cd`, no cambia. `ssh` a otra máquina: no cambia.»
- [ ] **Step 4:** Commit `feat: las sesiones de terminal siguen su cd`.

---

### Task 3: Ruta en la barra superior de la terminal

**Files:**
- Modify: `Taller/UI/PathBar.swift` — añadir `var isBusy = false` (atenúa a 0.45, `.disabled`, ayuda «La terminal está ocupada») y un cargador compartido:
  - `@Observable @MainActor final class PathMenus { private(set) var folder: URL?; private(set) var subfolders: [ProjectFolder]; private(set) var siblings: [String: [ProjectFolder]]; private(set) var branches: [String: String]; func show(_ folder: URL) }` — `show` lee fuera del hilo principal `FolderTree.level(atPath: folder)` (subcarpetas y ramas) y las madres de los trozos con `ProjectFolders.list(in:detectRepos: false)`, descartando respuestas de una carpeta anterior.
- Modify: `Taller/UI/ProjectsSection.swift` — `ProjectsTreeModel.loadSiblings` usa la misma función de lectura de madres que `PathMenus` (una `static func siblingLevels(for: URL) async -> [String: [ProjectFolder]]` en `PathMenus`), sin duplicarla.
- Modify: `Taller/Model/SessionModel.swift` — `var terminalBusy = false`.
- Modify: `Taller/Model/AppModel+Monitoring.swift` — en `refreshForegroundProgram`, para `recordKind == .terminal && !hostsClaude && !shellExited`: `terminalBusy = (terminal?.shellIsInForeground != true)`. En `AppModel.swift` (~757) la comprobación tras una tecla se hace también para esas sesiones.
- Modify: `Taller/Model/AppModel+Terminal.swift` — `func changeDirectory(to url: URL, for id: UUID)`: vuelve a comprobar `shellIsInForeground == true`, manda `TerminalDirectory.cdKeystrokes(to:)` con `terminal.send(text:)` y devuelve el foco a la terminal (como `sendPrompt`). Si está ocupada, `NSSound.beep()` y nada más.
- Modify: `Taller/UI/SessionToolbar.swift` — si `session.recordKind == .terminal && !session.hostsClaude`: `PathBar` con `PathMenus` propio (`@State`, `.task(id: session.record.path) { menus.show(...) }`), `isBusy: session.terminalBusy`, `onGo` → `changeDirectory`, `onOther` → `NSOpenPanel` que empieza en la carpeta de la sesión y hace `changeDirectory`. Ancho máximo ~320 y mínimo ~140 para no pisar el resto de la barra.
- Modify: `docs/checklist-manual.md`

**Interfaces:**
- Consumes: `TerminalDirectory.cdKeystrokes(to:)` (Task 1); `terminalDirectoryChanged` (Task 2, la ruta se actualiza sola al llegar el OSC 7 del `cd`).

- [ ] **Step 1:** `PathMenus` + `isBusy` en `PathBar.swift`; `ProjectsTreeModel` usa `PathMenus.siblingLevels`.
- [ ] **Step 2:** `terminalBusy` y `changeDirectory`.
- [ ] **Step 3:** `SessionToolbar`.
- [ ] **Step 4:** `xcodebuild … build` → BUILD SUCCEEDED; `swift test --package-path Packages/TallerCore` → PASS.
- [ ] **Step 5:** Checklist: «Sesión de terminal: la barra de arriba lleva la ruta de su carpeta; «Entrar en…» y los trozos hacen el `cd` (se ve escrito en la terminal), la ruta y la fila se actualizan; con algo escrito a medias se borra antes. Con vim o `sleep 30` delante, la ruta sale atenuada y no hace nada. Las sesiones de Claude no la llevan.»
- [ ] **Step 6:** Commit `feat: ruta en la barra de la terminal que hace el cd`.

---

### Task 4: Verificación final

- [ ] `swift test --package-path Packages/TallerCore` → PASS.
- [ ] `xcodebuild -project Taller.xcodeproj -scheme Taller build` → BUILD SUCCEEDED.
- [ ] Decir al usuario qué queda sin probar a mano.
