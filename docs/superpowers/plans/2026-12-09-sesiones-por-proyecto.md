# Sesiones por proyecto — plan de implementación

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** La barra lateral agrupa las sesiones en secciones por proyecto, con filas de sesión más
legibles, fijar/color por proyecto y un reproductor compacto.

**Architecture:** La lógica de orden pasa de `SidebarLayout` (madre/hijas) a un `ProjectLayout`
nuevo en `TallerCore`, puro y con tests, que agrupa por clave de proyecto. `AppModel` resuelve la
clave de cada sesión (guardada en `SessionRecord.projectKey`), guarda fijados/plegados/colores por
proyecto en `UserDefaults` y expone las secciones. Las vistas (`SidebarView`, una cabecera nueva,
`SessionRow`, `PlayerCard`) pintan lo que el modelo da.

**Tech Stack:** Swift 6, SwiftUI, macOS 14, Swift Testing, XcodeGen.

**Spec:** `docs/superpowers/specs/2026-12-09-sesiones-por-proyecto-design.md`

## Global Constraints

- macOS 14, SwiftUI, Swift 6. Lógica pura en `TallerCore` con tests; vistas en `Taller/UI`.
- `sessions.json` antiguos cargan (campos nuevos con valor por defecto, `decodeIfPresent`) y una
  versión anterior de Taller lee el nuevo.
- Sin red, cuentas ni escritura fuera de `UserDefaults` y `sessions.json`.
- Sin nombres de Mercadona en código, tests ni docs.
- Sin cajas con borde ni colores fuera de `Theme`; animaciones ≤ 0,2 s y respetando *Reducir
  movimiento*.
- Ningún control del reproductor acepta el foco del teclado.
- Comentarios y textos en español, como el resto del repo. Commits sin trailer de coautoría.
- Tests: `swift test --package-path Packages/TallerCore`. App: `xcodegen generate && xcodebuild
  -project Taller.xcodeproj -scheme Taller build -quiet` (los ficheros nuevos de `Taller/` entran
  solos tras `xcodegen generate`).

## Review Focus

1. **Subcarpeta de un repo abierta como sesión** (`~/Desarrollo/ACME2/Modules`): cae en el proyecto
   ACME2, no en uno propio. → test en Task 1.
2. **Cerrar la última sesión de un proyecto fijado y volver a abrirlo**: la sección desaparece y al
   reabrir sigue fijada y con su color. → test en Task 2 (las preferencias no dependen de que haya
   sesiones).
3. **Sesión en espera de un proyecto plegado que deja de esperar**: tenía número; al dejar de
   esperar lo pierde y las demás no se corren. → test en Task 2.
4. **Proyecto plegado con la seleccionada dentro y luego ⌘K a otra oculta**: la cabecera marca la
   selección y la oculta elegida despliega su proyecto. → comprobación manual en Task 4.
5. **Carpeta borrada o git que falla/tarda**: la clave es la ruta, sin cuelgue ni salto. → test en
   Task 1 (`key` sin commonDir) y el límite de 0,5 s en Task 3.

---

### Task 1: Clave y nombre de proyecto

**Files:**
- Create: `Packages/TallerCore/Sources/TallerCore/ProjectIdentity.swift`
- Modify: `Packages/TallerCore/Sources/TallerCore/SessionRecord.swift` (campo nuevo y decoder)
- Test: `Packages/TallerCore/Tests/TallerCoreTests/ProjectIdentityTests.swift`, `SessionRecordTests` o el test de registro existente

**Interfaces:**
- Produces:
  - `public enum ProjectIdentity { static func key(path: String, commonDir: String?) -> String; static func name(key: String) -> String }`
  - `SessionRecord.projectKey: String?` (por defecto `nil`, `decodeIfPresent`).

- [ ] **Step 1: Tests**

```swift
@Test func conGitLaClaveEsElCommonDir() {
    #expect(ProjectIdentity.key(path: "/r/ACME2/Modules", commonDir: "/r/ACME2/.git") == "/r/ACME2/.git")
}
@Test func sinGitLaClaveEsLaRutaResuelta() {
    #expect(ProjectIdentity.key(path: "/tmp/x/../y", commonDir: nil) == "/tmp/y")
}
@Test func nombreDelRepoSinPuntoGit() {
    #expect(ProjectIdentity.name(key: "/r/ACME2/.git") == "ACME2")
    #expect(ProjectIdentity.name(key: "/r/bare.git") == "bare")
    #expect(ProjectIdentity.name(key: "/r/carpeta") == "carpeta")
}
@Test func registroAntiguoSinProjectKeyCarga() { /* JSON sin la clave → projectKey == nil */ }
@Test func projectKeySeConservaAlCodificar() { /* round-trip */ }
```

- [ ] **Step 2:** `swift test --package-path Packages/TallerCore --filter ProjectIdentityTests` → FAIL (no existe).
- [ ] **Step 3:** Implementar. `key`: `commonDir` tal cual si lo hay; si no,
  `URL(fileURLWithPath:).standardizedFileURL.resolvingSymlinksInPath().path`. `name`: última
  componente; si es `.git`, la anterior; si acaba en `.git`, sin el sufijo.
- [ ] **Step 4:** Tests del paquete en verde.
- [ ] **Step 5:** `git commit -m "feat: clave y nombre de proyecto de cada sesión"`

### Task 2: `ProjectLayout` (orden, números, arrastre, estado, títulos, migración)

**Files:**
- Create: `Packages/TallerCore/Sources/TallerCore/ProjectLayout.swift`
- Modify: `Packages/TallerCore/Sources/TallerCore/SessionText.swift` (`rowDetail`)
- Test: `Packages/TallerCore/Tests/TallerCoreTests/ProjectLayoutTests.swift`, `SessionTextTests.swift`

**Interfaces:**
- Consumes: `ProjectIdentity.name(key:)`, `SessionStatus`, `SessionKind`, `SessionRecord`, `InsertionMarker` (existe en `SidebarLayout.swift`; moverlo a `ProjectLayout.swift` en Task 6).
- Produces:

```swift
public enum StatusRank: Int, Comparable, Sendable { case inactive, idle, working, waiting }
public struct ProjectEntry: Equatable, Sendable {   // una por sesión, en orden de registro
    public let id: UUID; public let projectKey: String; public let rank: StatusRank
}
public struct ProjectSection: Equatable, Sendable {
    public let key: String; public let name: String
    public let pinned: Bool; public let collapsed: Bool
    public let sessions: [UUID]      // todas, en orden de registro
    public let worst: StatusRank     // de todas sus sesiones
}
public enum ProjectLayout {
    static func rank(_ status: SessionStatus, kind: SessionKind) -> StatusRank
    static func sections(_ entries: [ProjectEntry], pinned: Set<String>, collapsed: Set<String>) -> [ProjectSection]
    static func order(_ sections: [ProjectSection]) -> [UUID]                    // orden de la barra
    static func numbered(_ sections: [ProjectSection], waiting: Set<UUID>) -> [UUID]
    static func moveSession(_ moving: UUID, onto target: UUID, sections: [ProjectSection]) -> [UUID]?
    static func moveProject(_ moving: String, onto target: String, sections: [ProjectSection]) -> [UUID]?
    static func sessionMarker(moving: UUID, onto target: UUID, sections: [ProjectSection]) -> InsertionMarker?
    static func rowTitles(_ items: [(id: UUID, projectKey: String, customName: String?, branch: String?, folder: String)]) -> [UUID: String]
    static func migratedPins(_ records: [SessionRecord], key: (SessionRecord) -> String) -> Set<String>
    static func migratedColors(_ records: [SessionRecord], key: (SessionRecord) -> String) -> [String: Int]
}
extension SessionText {
    static func rowDetail(_ status: SessionStatus, kind: SessionKind, topic: String?, folder: String,
                          waitingSince: Date?, now: Date) -> String
}
```

Reglas (del spec, §2–§5):
- `sections`: proyectos fijados primero, luego el resto; dentro de cada bloque por la posición de su
  primera sesión; sesiones en orden de registro.
- `numbered`: recorre `order`; entra cada sesión de proyecto no plegado y cada sesión en `waiting`
  aunque su proyecto esté plegado.
- `moveSession`: solo dentro del mismo proyecto (si no, `nil`); devuelve el orden completo con
  `moving` antes de `target` si sube y después si baja. `nil` si no cambia nada.
- `moveProject`: solo dentro del mismo bloque (fijados / resto); devuelve `order` de las secciones
  reordenadas.
- `rank`: `.waiting`→waiting, `.working`→working, `.idle`→idle, resto→inactive; `kind == .terminal`→inactive.
- `rowTitles`: `customName` ?? `branch` ?? `folder`; títulos repetidos dentro del mismo proyecto,
  desde el segundo, con " · 2", " · 3".
- `migratedPins`: claves de los registros con `pinned == true`. `migratedColors`: por clave, el
  `colorIndex` del primer registro (orden de registro) que lo tenga.
- `rowDetail`: terminal → "Terminal · \(folder)"; working → la actividad; waiting → el mensaje;
  idle → "\(topic) · hace N min" (o solo "Terminó hace N min" sin tema, reutilizando el formato
  de `SessionText.activity`); resto → lo que da `SessionText.activity`.

- [ ] **Step 1: Tests** (`ProjectLayoutTests`), como mínimo:

```swift
@Test func agrupaPorProyectoEnOrdenDePrimeraAparicion()   // [a:r1, b:r2, c:r1] → r1[a,c], r2[b]
@Test func fijadosPrimero()                                 // pinned ["r2"] → r2 antes que r1
@Test func plegadoQuitaNumerosSalvoLasQueEsperan()           // r1 plegado [a,c], waiting [c] → numbered == [c, b]
@Test func alDejarDeEsperarPierdeElNumeroSinCorrerLasDemas() // mismo caso sin waiting → numbered == [b]
@Test func todasEsperandoLaSeccionSigue()                    // sections incluye r1 con sesiones
@Test func peorEstadoCuentaTodas()                          // ranks [idle, waiting] → worst == .waiting
@Test func fijadoSinSesionesNoSaleYAlVolverSigueFijado()     // pinned ["r9"] sin entradas → no hay sección; con entrada → pinned == true
@Test func moverSesionDentroDelProyecto()                   // c sobre a → [c, a, b]
@Test func moverSesionAOtroProyectoNoSePuede()              // a sobre b → nil
@Test func moverProyectoMueveTodasSusSesiones()              // r2 sobre r1 → [b, a, c]
@Test func moverProyectoEntreBloquesNoSePuede()
@Test func titulosRepetidosLlevanNumero()                    // dos "develop" en r1 → "develop", "develop · 2"
@Test func titulosUsanNombrePropioYSinGitLaCarpeta()
@Test func migraFijadosYColores()
@Test func terminalEsInactiva()
```

y en `SessionTextTests` un test por caso de `rowDetail` (terminal, working, waiting, idle con y sin tema).
- [ ] **Step 2:** `swift test --package-path Packages/TallerCore --filter ProjectLayoutTests` → FAIL.
- [ ] **Step 3:** Implementar en `ProjectLayout.swift` y `SessionText.swift`.
- [ ] **Step 4:** Todos los tests del paquete en verde.
- [ ] **Step 5:** `git commit -m "feat: orden de la barra por proyectos"`

### Task 3: `AppModel` por proyectos

**Files:**
- Modify: `Taller/Model/AppModel.swift` (bloque de la barra, `select`, `applySplit`, `close`, `move`, `insertionMarker`, `numberedOrder`, `orderedSessions`, `addRecord`), `Taller/Model/AppModel+Monitoring.swift` (`refreshGit`, `refreshRepoKey`), `Taller/Model/SessionModel.swift`
- Test: los de Task 2 cubren la lógica; aquí, compilación y comprobación manual.

**Interfaces:**
- Consumes: Task 1 y Task 2.
- Produces (lo usan las vistas):

```swift
// AppModel
var projectSections: [ProjectSection] { get }           // sin sesiones con clave pendiente
var projectKeysPending: Bool { get }                    // true hasta resolver las del arranque
func projectKey(for id: UUID) -> String
func projectName(for id: UUID) -> String
func isProjectPinned(_ key: String) -> Bool
func setProjectPinned(_ pinned: Bool, key: String)
func isProjectCollapsed(_ key: String) -> Bool
func toggleProject(_ key: String)
func projectColor(_ key: String) -> Int?
func setProjectColor(_ index: Int?, key: String)
func rowTitle(for id: UUID) -> String
func moveProject(_ moving: String, onto target: String) -> Bool
func projectMarker(moving: String, onto target: String) -> InsertionMarker?   // anchor = primera sesión del proyecto destino
func closeProjectNeedsConfirmation(_ key: String) -> Bool
func closeProject(_ key: String)
func newSession(inProject key: String, kind: SessionKind)   // en la carpeta principal del proyecto
// SessionModel
var awaitingProjectKey: Bool
```

- `UserDefaults`: `pinnedProjects` ([String]), `collapsedProjects` ([String]), `projectColors`
  ([String: Int]), `projectsMigrated` (Bool). La migración corre una vez, tras resolver las claves
  del arranque, con `migratedPins`/`migratedColors`; después `pinned` y `colorIndex` del registro
  se dejan de escribir. Quitar `collapsedGroups`, `toggleGroup`, `hiddenHead`, `realHead`,
  `setPinned(_:for:)`, `setColor(_:for:)` y `dropIDs` de grupos; `parentID` se sigue guardando.
- **Arranque**: los registros sin `projectKey` se resuelven a la vez con
  `GitInspector.repoIdentity` y un límite de 0,5 s (`withTaskGroup` + `Task.sleep`); con clave,
  `ProjectIdentity.key(path:commonDir:)`; sin ella, por ruta. Mientras, `projectKeysPending = true`.
- **Sesión nueva** (`addRecord`): `awaitingProjectKey = true` y la misma resolución con 0,5 s; al
  llegar o vencer, se guarda `projectKey` y `awaitingProjectKey = false`.
- `refreshGit`/`refreshRepoKey`: si la clave calculada difiere de `record.projectKey`, se actualiza,
  se guarda y `sidebarOrderChanged()`.
- `select`/`applySplit`: seleccionar una sesión de un proyecto plegado lo despliega, salvo que esté
  en espera (ya se ve arriba). `toggleProject` ya no mueve la selección.
- `keepSecondaryVisible` y `numberedOrder` usan `ProjectLayout.numbered`.
- `newSession(inProject:)`: abre en la carpeta principal del proyecto = la ruta de la primera
  sesión del proyecto que no sea worktree enlazado, o la de la primera si todas lo son. *Nuevo worktree…* usa
  `actions.newWorktree(from:)` con esa sesión.

- [ ] **Step 1:** Cambios de `SessionModel` y `AppModel` según lo de arriba.
- [ ] **Step 2:** `xcodegen generate && xcodebuild -project Taller.xcodeproj -scheme Taller build -quiet` → compila (las vistas que usan lo quitado se ajustan lo justo para compilar; su rediseño es Task 4–5).
- [ ] **Step 3:** `swift test --package-path Packages/TallerCore` en verde.
- [ ] **Step 4:** `git commit -m "feat: el modelo agrupa la barra por proyectos"`

### Task 4: Secciones, cabecera de proyecto y "Necesitan tu atención"

**Files:**
- Create: `Taller/UI/ProjectHeader.swift`
- Modify: `Taller/UI/SidebarView.swift`, `Taller/TallerApp.swift` (menú Sesión: *Fijar proyecto* / *Dejar de fijar*, sustituye al `Fijar arriba` deshabilitado de la línea ~145), `Taller/UI/ProjectsSection.swift` (título "Abrir proyecto")
- Test: comprobación manual

**Interfaces:**
- Consumes: Task 3.
- Produces: `struct ProjectHeader: View { let section: ProjectSection; let actions: AppActions }`.

Spec §3, §4, §6, §8, §9:
- Cabecera ~26 pt: triángulo · `SessionAvatarView` 18 pt con `projectColor` · nombre 12 pt semibold
  `Theme.text` · `pin.fill` gris si fijado · nº de sesiones en gris · plegado: punto con el color de
  `worst` · `+` al pasar el ratón con menú *Nueva sesión de Claude Code* / *Nueva terminal* /
  *Nuevo worktree…* (solo repo). Clic en la cabecera o el triángulo pliega.
- Fondo de seleccionada en la cabecera si el proyecto está plegado y contiene la seleccionada
  (secundaria: el tenue). Valores de fondo en Task 5.
- Menú contextual: Fijar/Dejar de fijar, Color ▸ (`Theme.avatarColorNames`), Plegar/Desplegar,
  Abrir en Finder, Cerrar todas las sesiones… (confirmación si `closeProjectNeedsConfirmation`).
- Arrastrar cabecera sobre cabecera: `moveProject`, línea de `projectMarker`. Tipo de arrastre
  propio nuevo (`ProjectHeaderDrag`, `Transferable`), como `SessionRowDrag`.
- Sesiones: arrastrar solo reordena dentro del proyecto (`move` → `moveSession`); la línea solo
  sale si `sessionMarker` no es `nil`. Arrastrar a la zona de terminales para dividir, igual.
- "Necesitan tu atención" arriba con una barra vertical de 2 pt en `Theme.attentionTitle` a la
  izquierda del grupo; sus filas llevan el prefijo "Proyecto · " en el título.
- Etiquetas de grupo 11 pt semibold, mayúsculas con `tracking(0.6)`, `Theme.tertiaryText`. 10 pt
  entre proyectos, 2 pt entre sesiones.
- Mientras `projectKeysPending`, la lista de proyectos no se pinta (solo el resto de la barra).
- `ProjectsSection`: cabecera "Abrir proyecto"; nada más cambia.

- [ ] **Step 1:** `ProjectHeader` y cambios de `SidebarView`/menús.
- [ ] **Step 2:** Compilar (comando de Global Constraints).
- [ ] **Step 3:** Instalar con `scripts/install.sh` (si Taller está abierta, avisa: pedir al usuario que la cierre) y comprobar: 2 sesiones de un repo + 1 de otro salen en dos secciones; plegar con la seleccionada dentro marca la cabecera; ⌘K a una oculta despliega; fijar sube el proyecto; ⌘1…⌘9 coinciden con lo visible.
- [ ] **Step 4:** `git commit -m "feat: secciones por proyecto en la barra lateral"`

### Task 5: Fila de sesión nueva

**Files:**
- Modify: `Taller/UI/SessionRow.swift`, `Taller/UI/Theme.swift`
- Delete (si queda sin uso): `Taller/UI/SessionGroupChrome.swift`

**Interfaces:**
- Consumes: `AppModel.rowTitle(for:)`, `SessionText.rowDetail`, `session.contextGauge`, `Theme.context(_:)`.
- Produces: `SessionRow(session:shortcut:isSelected:isSecondary:showsProject:insertion:isDragged:actions:)` (sin `layout`).

Spec §5 y §7:
- Sin avatar; sangría alineada con el nombre del proyecto de la cabecera.
- Indicador 12 pt: working → anillo (`Circle().trim(0, 0.7)`, `Theme.accent`) girando 1 vuelta/s,
  estático con *Reducir movimiento*; waiting → punto `Theme.attentionTitle`; idle → `checkmark`
  en `Theme.added.opacity(0.7)`; inactive → círculo vacío `Theme.mutedText`; terminal → icono
  `terminal` en `Theme.mutedText`.
- Línea 1: `rowTitle` (con "Proyecto · " delante si `showsProject`), ⌘N al pasar el ratón, git
  ●/↑↓ como hoy. Línea 2: `rowDetail`, 12 pt `Theme.secondaryText`, en `Theme.attentionTitle` si
  espera; el % de contexto en `Theme.mono(11)` a la derecha.
- Barra de contexto de 2 pt al pie, ancho proporcional, `Theme.context(level)`, siempre que haya
  dato. La barra de permiso, igual.
- `Theme.selectedRow` → `Theme.accent.opacity(0.18)`; nuevo `Theme.secondarySelectedRow` =
  `Theme.accent.opacity(0.08)`. Nombre en semibold si seleccionada.
- Menú contextual: el de hoy sin *Color* ni *Plegar grupo*; *Fijar proyecto* / *Dejar de fijar*.

- [ ] **Step 1:** Reescribir la fila y los colores.
- [ ] **Step 2:** Compilar.
- [ ] **Step 3:** Instalar y mirar en claro y oscuro: los cuatro estados, terminal, contexto, selección y secundaria.
- [ ] **Step 4:** `git commit -m "feat: filas de sesión con estado, actividad y contexto"`

### Task 6: Reproductor compacto y limpieza

**Files:**
- Modify: `Taller/UI/PlayerCard.swift`, `Taller/UI/ShortcutsSheet.swift` / `TallerCore/KeyboardShortcuts.swift` (si nombran grupos o fijar sesión), `docs/checklist-manual.md`
- Delete: `Packages/TallerCore/Sources/TallerCore/SidebarLayout.swift` y `SidebarLayoutTests.swift` (mover antes `InsertionMarker` a `ProjectLayout.swift`)

**Interfaces:**
- Consumes: `PlayerModel` tal cual.

Spec §10:
- `@AppStorage("playerExpanded")` por defecto `false`. Plegado: fila ~32 pt con icono sonando/pausa
  · "título — artista" en una línea · ⏯ · ⏭; fondo `palette.background` con `opacity(0.6)`, sin
  borde. Clic en la fila (fuera de los botones) despliega la tarjeta actual; un chevron arriba a la
  derecha la pliega. Invitación y estados sin música: la tarjeta de hoy.
- Botones con el mismo `cardButton()` (sin foco).

- [ ] **Step 1:** Reproductor compacto.
- [ ] **Step 2:** Borrar `SidebarLayout` y lo que quede sin uso; `swift test --package-path Packages/TallerCore` y compilar, ambos en verde.
- [ ] **Step 3:** Añadir a `docs/checklist-manual.md` las comprobaciones de Task 4 y 5 y el reproductor (plegar/desplegar, foco sigue en la terminal tras pulsar ⏯).
- [ ] **Step 4:** `git commit -m "feat: reproductor compacto y fuera el anidado antiguo"`
