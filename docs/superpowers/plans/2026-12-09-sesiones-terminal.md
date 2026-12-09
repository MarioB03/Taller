# Sesiones de terminal — plan de implementación

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** poder abrir una sesión que sea solo una terminal (`$SHELL -l`) en vez de Claude Code, eligiéndolo de forma visible, sin atajos nuevos.

**Architecture:** `SessionRecord.kind` (`claude` | `terminal`) decide en `LaunchCommand` qué se lanza. `AppModel` abre sesiones con un `kind` y la interfaz lo consulta para quitar lo que es solo de Claude. La elección se hace en la paleta de nueva sesión (selector), la pantalla vacía, el menú contextual de una sesión y ⌘K.

**Tech Stack:** Swift 6, SwiftUI (macOS 14), Swift Testing, XcodeGen.

**Spec:** `docs/superpowers/specs/2026-12-09-sesiones-terminal-design.md` (léelo entero).

## Global Constraints

- Rama `feat/sesiones-terminal`. Un commit por tarea, mensajes `feat:`/`fix:`/`docs:` en español. Nunca el trailer `Co-Authored-By`.
- Lógica pura en `Packages/TallerCore` con tests: `swift test --package-path Packages/TallerCore` (`HookServerTests.pararServidoresCierraTodosSusDescriptores` es un test inestable conocido: si falla solo él, repetir una vez).
- Compilar: `xcodegen generate >/dev/null && xcodebuild -project Taller.xcodeproj -scheme Taller -configuration Debug build -quiet`; sin errores ni warnings nuevos (admitidos: `TerminalLink.swift:144`, `TerminalSession.swift:432`). En zsh no hay `PIPESTATUS`.
- **Sin atajos de teclado nuevos** (decisión del usuario).
- Textos de la UI exactos: selector "Claude Code" / "Terminal"; acciones de fila "Abrir con Claude" / "Abrir terminal"; botones de la pantalla vacía "Nueva sesión de Claude…" / "Nueva terminal…"; menú contextual "Abrir terminal aquí"; ⌘K "Nueva terminal…".
- Icono de una terminal en la barra: SF Symbol `terminal`, tintado con el color de la sesión.
- `sessions.json`: `kind` se lee con `decodeIfPresent` y valor por defecto `claude`; no se escribe cuando es `claude`.
- Una terminal lanza siempre `exec "$SHELL" -l` en su carpeta, sin `claude` en ningún modo.
- Solo colores de `Theme`; sin red.

## Review Focus

1. **`sessions.json` antiguo**: carga todas las sesiones como Claude; una versión anterior de Taller lee el fichero nuevo (test en Tarea 1).
2. **Reabrir la app con una terminal**: vuelve a abrir la shell; nunca lanza `claude --continue` (test en Tarea 1).
3. **Una terminal nunca entra en *Necesitan tu atención*** ni cuenta para ⌘⇧A, aunque se pulse una tecla o llegue un evento (Tarea 2).
4. **El selector vuelve a *Claude Code*** cada vez que se abre la paleta, también tras abrirla desde "Nueva terminal…" y cerrarla (Tarea 3).
5. **Lo que es solo de Claude no aparece en una terminal**: Conversaciones, Argumentos, "Abrir Claude Code" al cerrarse Claude, relanzar retomando conversación (Tarea 2).

---

### Task 1: Tipo de sesión en el registro y en el comando de arranque

**Files:**
- Modify: `Packages/TallerCore/Sources/TallerCore/SessionRecord.swift`, `SessionRegistry.swift`, `LaunchCommand.swift`
- Test: `SessionRecordTests.swift`, `SessionRegistryTests.swift`, `LaunchCommandTests.swift` (los que existan; crea el que falte)

**Interfaces:**
- Produces:

```swift
public enum SessionKind: String, Codable, Sendable { case claude, terminal }
// SessionRecord
public var kind: SessionKind            // por defecto .claude
// SessionRegistry
public mutating func addNew(path: String, kind: SessionKind = .claude) -> SessionRecord
// LaunchCommand: con kind == .terminal, make(...) devuelve `exec "$SHELL" -l` en .fresh y .restore,
// y launchesClaude(record:mode:) devuelve false.
```

- [ ] **Step 1: tests que fallan**:
  - `registroAntiguoEsClaude`: JSON sin `kind` → `.claude`.
  - `terminalIdaYVuelta`: `kind = .terminal` codifica y decodifica igual.
  - `claudeNoEscribeKind`: el JSON de un registro `.claude` no contiene la clave `kind`.
  - `terminalArrancaSoloLaShell`: `make` con `.terminal` en `.fresh` y en `.restore` (también con `claudeWasRunning = true` y `claudeSessionID` puesto) == `#"exec "$SHELL" -l"#`; `launchesClaude` == false.
  - `addNewConTipo`: `addNew(path:kind: .terminal).kind == .terminal`; sin `kind`, `.claude`.
- [ ] **Step 2:** comprobar que fallan.
- [ ] **Step 3:** implementar.
- [ ] **Step 4:** suite completa → PASS.
- [ ] **Step 5:** commit `feat: tipo de sesión (Claude Code o terminal) en el registro y el arranque`.

### Task 2: Modelo y sesión de terminal sin lo que es de Claude

**Files:**
- Modify: `Taller/Model/AppModel.swift` (y extensiones `AppModel+Hooks.swift`, `AppModel+Monitoring.swift` si hace falta), `Taller/Model/SessionModel.swift`, `Taller/UI/AppActions.swift`, `Taller/UI/PaneView.swift`, `Taller/UI/SessionRow.swift`, `Taller/UI/Theme.swift`, `Taller/UI/SessionToolbar.swift`, `Taller/UI/CommandPalette.swift`, `Taller/UI/MenuBarMenu.swift`

**Interfaces:**
- Consumes: `SessionKind`, `addNew(path:kind:)` (Tarea 1).
- Produces:
  - `SessionModel.kind: SessionKind` (de su registro).
  - `AppModel.openFolder(_ url: URL, kind: SessionKind = .claude)`; `AppActions.openProject(_ url: URL, kind: SessionKind = .claude)`.
  - `AppModel.openTerminal(nextTo id: UUID)` y `AppActions.openTerminal(nextTo:)`: terminal nueva en la carpeta de la sesión `id` (su worktree si lo es), seleccionada.
  - El worktree: `WindowState.worktreeKind: SessionKind` que la hoja de worktree usa al crear la sesión (Tarea 3 lo pone).

- [ ] **Step 1:** abrir con `kind` y lanzar según `kind` (ya lo hace `LaunchCommand`). Una terminal nueva no hereda `claudeArguments`.
- [ ] **Step 2:** una terminal nunca pasa a esperar ni entra en *Necesitan tu atención* ni en ⌘⇧A: ignora eventos de hooks y la transición por tecla; su estado tras lanzar se muestra como "Terminal" en la fila y la barra superior, no como "Claude cerrado". Al terminar su shell, "Reabrir" vuelve a abrir la shell (sin `setClaudeWasRunning`).
- [ ] **Step 3:** quitar en una terminal: Conversaciones, Argumentos, "Abrir Claude Code", nueva conversación, y sus entradas en ⌘K, menú contextual y barra de menús.
- [ ] **Step 4:** icono `terminal` (SF Symbol) tintado con el color de la sesión en lugar del avatar del repo, en la fila, la barra superior y la capa de dividir.
- [ ] **Step 5:** "Abrir terminal aquí" en el menú contextual de cualquier sesión (Claude o terminal) → `openTerminal(nextTo:)`.
- [ ] **Step 6:** compilar → éxito sin warnings nuevos; suite → PASS.
- [ ] **Step 7:** commit `feat: sesiones de terminal sin las funciones de Claude Code`.

### Task 3: Elegir al crear: paleta, pantalla vacía y ⌘K

**Files:**
- Modify: `Taller/UI/NewSessionPalette*.swift`, `Taller/UI/WindowState.swift`, `Taller/UI/PaneView.swift` (pantalla vacía), `Taller/UI/CommandPalette.swift`, `Taller/UI/WorktreeSheet.swift`, `Taller/UI/AppActions.swift`

**Interfaces:**
- Consumes: `openProject(_:kind:)`, `WindowState.worktreeKind` (Tarea 2).
- Produces: `WindowState.newSessionKind: SessionKind`; `AppActions.newSession(kind: SessionKind = .claude)`.

- [ ] **Step 1:** selector segmentado "Claude Code" / "Terminal" arriba de la paleta, junto al buscador, ligado a `newSessionKind`; se pone a `.claude` cada vez que se abre la paleta salvo que se abra con `newSession(kind: .terminal)`, y vuelve a `.claude` al cerrarla. Lo elegido se aplica a abrir carpeta, a "Otra carpeta…" y al worktree (`worktreeKind`).
- [ ] **Step 2:** el texto de la acción de la fila cambia: "Abrir con Claude" / "Abrir terminal".
- [ ] **Step 3:** pantalla vacía: "Nueva sesión de Claude…" (`newSession()`) y "Nueva terminal…" (`newSession(kind: .terminal)`), en lugar del botón actual.
- [ ] **Step 4:** ⌘K: entrada "Nueva terminal…" → `newSession(kind: .terminal)`.
- [ ] **Step 5:** compilar → éxito sin warnings nuevos.
- [ ] **Step 6:** commit `feat: elegir Claude Code o terminal al crear una sesión`.

### Task 4: Lista manual

**Files:**
- Modify: `docs/checklist-manual.md`

- [ ] **Step 1:** sección *Sesiones de terminal*: selector en la paleta (y que vuelve a Claude Code), botones de la pantalla vacía, ⌘K, "Abrir terminal aquí" (también desde una sesión en worktree), worktree como terminal, icono y color en la barra, sin nada de Claude (Conversaciones, Argumentos, atención, ⌘⇧A), reabrir la app con una terminal, reabrir tras `exit`, se anida, fija, arrastra y divide como las demás, `sessions.json` antiguo carga.
- [ ] **Step 2:** commit `docs: comprobaciones manuales de las sesiones de terminal`.
