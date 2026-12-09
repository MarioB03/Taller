# Dividido y anidado — plan de implementación

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** cerrar y redimensionar cada panel de la pantalla dividida, y anidar en la barra solo las sesiones que tienen padre (creadas desde otra, o worktrees bajo la carpeta principal).

**Architecture:** la regla de anidado vive en `SidebarLayout` (TallerCore), que pasa a agrupar por padre efectivo en vez de por clave de repo. `GitInspector` dice si una carpeta es un worktree enlazado. `SessionRecord.parentID` se fija al crear desde otra sesión. La fracción de la pantalla dividida es lógica pura en `SessionLayout`; `PaneArea` la pinta con una línea arrastrable y congela la PTY durante el gesto.

**Tech Stack:** Swift 6, SwiftUI (macOS 14), Swift Testing, XcodeGen.

**Spec:** `docs/superpowers/specs/2026-12-09-dividido-y-anidado-design.md` (léelo entero). Contexto de la barra: `docs/superpowers/specs/2026-12-09-barra-lateral-design.md`.

## Global Constraints

- Rama `fix/dividido-y-anidado`. Un commit por tarea, mensajes en español. Nunca el trailer `Co-Authored-By`.
- Tests: `swift test --package-path Packages/TallerCore` (`HookServerTests.pararServidoresCierraTodosSusDescriptores` es inestable conocido: repetir una vez si falla solo él).
- Compilar: `xcodegen generate >/dev/null && xcodebuild -project Taller.xcodeproj -scheme Taller -configuration Debug build -quiet`; sin errores ni warnings nuevos (admitidos `TerminalLink.swift:144`, `TerminalSession.swift:432`). En zsh no hay `PIPESTATUS`.
- Panel mínimo 320 pt; zona de agarre 6 pt; fracción por defecto 0,5; clave `UserDefaults` "splitFraction"; doble clic → 0,5.
- Ayuda del botón ×: "Quitar de la pantalla dividida". Visible al pasar el ratón por la cabecera.
- `parentID` y la detección de worktree no se escriben si no hacen falta (`parentID` nil no se escribe).
- Solo colores de `Theme`; sin red; sin atajos nuevos.

## Review Focus

1. **Abrir dos veces la misma carpeta desde la paleta**: las dos sesiones quedan sueltas (test en Tarea 1).
2. **Cerrar la sesión padre**: sus hijas aparecen sueltas en su sitio, sin huecos ni números raros (test en Tarea 1).
3. **Worktree abierto desde la paleta sin la carpeta principal abierta**: suelto; al abrir después la principal, se anida bajo ella (test en Tarea 1).
4. **Ventana estrecha (< 641 pt de zona de terminales)**: la línea no deja ningún panel por debajo de 320 pt; se queda en 50/50 (test en Tarea 3).
5. **Cerrar el panel izquierdo**: el derecho pasa a ser la seleccionada, con el foco, y deja de haber secundaria (Tarea 3).

---

### Task 1: Regla de anidado por padre (lógica pura)

**Files:**
- Modify: `Packages/TallerCore/Sources/TallerCore/SidebarLayout.swift`, `SessionRecord.swift`, `GitInspector.swift`
- Test: `SidebarLayoutTests.swift`, `SessionRecordTests.swift`, `GitInspectorTests.swift`

**Interfaces:**
- Produces:

```swift
// SidebarEntry gana:
public let parentID: UUID?          // SessionRecord.parentID
public let isLinkedWorktree: Bool   // carpeta = worktree enlazado
// init(id:pinned:repoKey:parentID: = nil, isLinkedWorktree: = false)
// SidebarRow.groupKey pasa a ser el uuidString de la cabeza del grupo (collapsed usa esas claves).
public var parentID: UUID?          // en SessionRecord, tolerante, no se escribe si es nil
// GitInspector
public static func isLinkedWorktree(revParseOutput: String, in path: String) -> Bool
public static func repoIdentity(at path: String) async -> (key: String, isLinkedWorktree: Bool)?
// GitInfo gana `isLinkedWorktree: Bool` (por defecto false), rellenado por `check`.
```

- [ ] **Step 1: tests que fallan** en `SidebarLayoutTests` (los nombres de la spec §Pruebas): `mismaCarpetaSinPadreQuedaSuelta`, `padreExplicitoAnida`, `worktreeSinPadreVaBajoLaPrincipal`, `worktreeSinPrincipalQuedaSuelto`, `padreEnOtroBloqueQuedaSuelta`, `padreCerradoQuedaSuelta`, `cadenaVaBajoLaRaiz`; adapta los tests existentes que anidaban por repo para que creen el parentesco con `parentID` (mismo comportamiento esperado de reordenar, plegar, madre en espera, numerado). `SessionRecordTests`: `parentIDAusenteEsNil`, `parentIDNilNoSeEscribe`, ida y vuelta. `GitInspectorTests`: el worktree real del test existente `repoYWorktreeCompartenClaveYCommonDir` → `isLinkedWorktree` true en el worktree y false en el principal; y el parseo puro.
- [ ] **Step 2:** comprobar que fallan.
- [ ] **Step 3:** implementar. Padre efectivo de cada entrada, en su bloque: `parentID` si está en el bloque (subiendo a su raíz si es hija); si no y es worktree enlazado, la primera entrada del bloque con la misma `repoKey`, no worktree enlazado y sin padre efectivo; si no, ninguno. Las hijas se colocan tras su cabeza en el orden de entrada. `reorder`/`insertionMarker`/`numbered`/`displayRows`/`ordered` siguen funcionando sobre los grupos así formados.
- [ ] **Step 4:** suite completa → PASS.
- [ ] **Step 5:** commit `fix: anidar en la barra solo las sesiones con padre (creadas desde otra o worktrees)`.

### Task 2: Guardar el padre al crear y pasar la regla a la app

**Files:**
- Modify: `Taller/Model/AppModel.swift` (y `AppModel+Monitoring.swift` donde se pide la clave de repo), `Taller/Model/SessionModel.swift`, `Taller/UI/WorktreeSheet.swift` o donde se crea la sesión del worktree, `Taller/UI/SidebarView.swift`/`SessionRow.swift` si usan `groupKey` como clave de repo.

**Interfaces:**
- Consumes: Tarea 1.
- Produces: `SessionModel.isLinkedWorktree: Bool`; `sidebarRows` construye `SidebarEntry` con `parentID` e `isLinkedWorktree`; `collapsedGroups` usa claves de cabeza (las antiguas guardadas se ignoran: guardar con clave nueva "collapsedSidebarHeads").

- [ ] **Step 1:** al crear un worktree desde una sesión y al retomar una conversación desde una sesión (`openConversation` con origen), poner `parentID` = la sesión de origen. Abrir desde la paleta no pone padre.
- [ ] **Step 2:** `refreshRepoKey` rellena también `isLinkedWorktree` (con `repoIdentity`) y llama a `sidebarOrderChanged()` como hoy.
- [ ] **Step 3:** plegar/desplegar, menú contextual y VoiceOver siguen funcionando con la clave nueva.
- [ ] **Step 4:** compilar → éxito; suite → PASS.
- [ ] **Step 5:** commit `fix: las sesiones creadas desde otra recuerdan su padre`.

### Task 3: Cerrar y redimensionar paneles

**Files:**
- Modify: `Packages/TallerCore/Sources/TallerCore/SessionLayout.swift` (+ test), `Taller/UI/PaneView.swift` (`Layout`, `PaneHeader`, línea divisoria), `Taller/UI/WindowState.swift`, `Taller/Model/AppModel.swift`, `Taller/UI/AppActions.swift`

**Interfaces:**
- Produces:
  - `SessionLayout.splitWidths(total: CGFloat, fraction: Double, minimum: CGFloat) -> (left: CGFloat, right: CGFloat)` (con 1 pt de separador descontado; si `total - 1 < 2 * minimum`, 50/50; si no, fracción acotada para que ninguno baje de `minimum`). Usa `Double` en TallerCore si `CGFloat` no está disponible allí.
  - `WindowState.splitFraction: Double` (UserDefaults "splitFraction", por defecto 0,5), `splitResizing: Bool`.
  - `AppModel.closePane(_ pane: PaneID)`: `.secondary` → sale de la pantalla dividida; `.primary` → la secundaria pasa a seleccionada y sale de la pantalla dividida. Guarda.
  - `AppActions.closePane(_:)`: llama al modelo y pone el foco en `.primary`.

- [ ] **Step 1:** tests de `splitWidths`: 50/50 por defecto; fracción 0,8 en 1001 pt acotada al mínimo derecho 320; total pequeño → 50/50; suma == total - 1.
- [ ] **Step 2:** implementar y pasar tests.
- [ ] **Step 3:** `Layout` usa `splitWidths` con `window.splitFraction`. Línea divisoria arrastrable (6 pt de agarre, cursor `resizeLeftRight`), `splitResizing` congela `settledSize` como hace `sidebarResizing`; doble clic → 0,5.
- [ ] **Step 4:** × en `PaneHeader` al pasar el ratón, `.help("Quitar de la pantalla dividida")`, `accessibilityLabel` igual.
- [ ] **Step 5:** compilar → éxito; suite → PASS.
- [ ] **Step 6:** commit `feat: cerrar y redimensionar cada panel de la pantalla dividida`.

### Task 4: Lista manual

**Files:** `docs/checklist-manual.md`

- [ ] **Step 1:** en *Barra lateral (v1.9)* sustituir los ítems que decían "mismo repo se anida" por la regla nueva (misma carpeta suelta, padre explícito, worktree bajo la principal, padre cerrado, plegado tras reabrir) y añadir *Pantalla dividida*: × en cada panel (izquierdo y derecho), arrastrar la línea, mínimos, doble clic, ancho recordado al reabrir, la terminal no se redimensiona a mitad de arrastre.
- [ ] **Step 2:** commit `docs: comprobaciones manuales del dividido y del anidado`.
