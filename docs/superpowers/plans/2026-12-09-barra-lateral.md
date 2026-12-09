# Barra lateral, atajos, pantalla vacía y color — plan de implementación

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** barra lateral plegable y redimensionable, sesiones del mismo repo anidadas, fijar arriba, hoja de atajos ⌘/, pantalla vacía con recientes y color elegido por sesión.

**Architecture:** toda decisión de orden, anidado, arrastre y atajos es lógica pura en `TallerCore` (`SidebarLayout`, `KeyboardShortcuts`) con tests de Swift Testing. `AppModel` calcula las filas a partir de esa lógica y sustituye el orden del registro por el *orden de la barra* en ⌘1…⌘9, ⌘⇧A y el panel secundario. Las vistas solo pintan.

**Tech Stack:** Swift 6, SwiftUI (macOS 14), Swift Testing, XcodeGen.

**Spec:** `docs/superpowers/specs/2026-12-09-barra-lateral-design.md` (léelo entero antes de empezar).

## Global Constraints

- Rama `feat/barra-lateral`, sale de `develop`. Un commit por tarea, mensajes `feat:`/`fix:`/`docs:` en español. Nunca el trailer `Co-Authored-By`.
- Lógica pura en `Packages/TallerCore` con tests; vistas en `Taller/UI`. Tests: `swift test --package-path Packages/TallerCore`.
- Compilar la app: `xcodegen generate && xcodebuild -project Taller.xcodeproj -scheme Taller -configuration Debug build -quiet` (hace falta `xcodegen generate` al crear ficheros nuevos en `Taller/`).
- `sessions.json` antiguos cargan; claves nuevas opcionales al decodificar.
- Sin red, sin colores fuera de `Theme.avatarPalette`, sin cajas con borde; textos de la UI en español.
- Ancho de barra: mínimo 220, máximo 420, por defecto 272. Plegar: ⌃⌘S. Hoja de atajos: ⌘/.
- Sin nombres de Mercadona en código, tests ni docs.

## Review Focus

1. **Una sesión pasa a esperar y vuelve**: los números ⌘1…⌘9 no cambian en ningún momento (test en Tarea 2).
2. **Madre en espera con hijas**: en *Sesiones* la primera hija hace de cabeza, con `+N` si el grupo está plegado; nada queda sangrado bajo una madre ausente (test en Tarea 2).
3. **Se cierra la madre de un grupo**: la siguiente hija pasa a madre sola, y un grupo de una sola sesión deja de ser grupo (sin triángulo ni sangría) (test en Tarea 2).
4. **Repo sin git o `rev-parse` que falla**: la sesión va suelta, nunca se anida con otra que tampoco tiene clave (`nil` ≠ `nil` a efectos de grupo) (test en Tarea 2).
5. **Plegar con la sesión seleccionada dentro**: la selección pasa a la madre y la terminal con foco no queda oculta (comprobado a mano en Tarea 8; la regla, en Tarea 4).

---

### Task 1: Datos nuevos en TallerCore (clave de repo, fijar, color, reordenar)

**Files:**
- Modify: `Packages/TallerCore/Sources/TallerCore/GitInspector.swift`
- Modify: `Packages/TallerCore/Sources/TallerCore/SessionRecord.swift`
- Modify: `Packages/TallerCore/Sources/TallerCore/SessionRegistry.swift`
- Test: `GitInspectorTests.swift`, `SessionRegistryTests.swift` (y un `SessionRecordTests` dentro del de registro si no hay fichero propio)

**Interfaces:**
- Produces:
  - `GitInspector.commonDir(revParseOutput: String, in path: String) -> String?` — de la salida de `rev-parse --git-dir --git-common-dir`, la segunda línea como ruta absoluta, estandarizada y con enlaces resueltos (misma función `absolute` que `isLinkedWorktree`, súbela a `private static`). `nil` si la salida no tiene dos líneas.
  - `GitInspector.repoKey(at url: URL) async -> String?` — ejecuta solo `rev-parse --git-dir --git-common-dir` fuera del pool cooperativo (como `check`) y devuelve `commonDir(...)`; `nil` si no es repo o falla.
  - `GitInfo.commonDir: String?` (nuevo parámetro de `init` con valor por defecto `nil`), relleno en `inspectSync` con la misma salida que ya calcula `linked`.
  - `SessionRecord.pinned: Bool` (defecto `false`) y `SessionRecord.colorIndex: Int?`; `SessionRecord.cleanColor(_ raw: Int?) -> Int?` devuelve el valor solo si está en `0..<6`. Ambos en `CodingKeys`, `decodeIfPresent` y en `init` con valores por defecto.
  - `SessionRegistry.reorder(to ids: [UUID])` — reordena `records` según `ids`; si `ids` no es una permutación exacta de los ids actuales, no hace nada.

- [ ] **Step 1: Tests que fallan**
  - `commonDirDeUnWorktreeEsElGitDelRepo`: salida `"/r/.git/worktrees/w\n/r/.git"` en `/r-w` → `"/r/.git"` (usa rutas de `FileManager.temporaryDirectory` reales para que `resolvingSymlinksInPath` sea estable).
  - `commonDirRelativoSeResuelveRespectoALaCarpeta`: `".git\n.git"` en `<tmp>/repo` → `<tmp>/repo/.git`.
  - `commonDirConSalidaRaraEsNil`: `""` y `"una"` → `nil`.
  - `recordAntiguoCargaSinFijarNiColor`: JSON sin `pinned`/`colorIndex` → `pinned == false`, `colorIndex == nil`.
  - `recordNuevoConservaFijarYColor`: ida y vuelta por `JSONEncoder`/`JSONDecoder` con `pinned: true, colorIndex: 3`.
  - `colorFueraDeRangoEsAutomatico`: `cleanColor(6) == nil`, `cleanColor(-1) == nil`, `cleanColor(5) == 5`.
  - `reorderAplicaLaPermutacion` y `reorderIgnoraListasQueNoCoinciden` (falta un id, sobra uno, duplicado).
- [ ] **Step 2:** `swift test --package-path Packages/TallerCore` → fallan por símbolos que no existen.
- [ ] **Step 3:** implementar las interfaces de arriba.
- [ ] **Step 4:** tests → PASS (todos, no solo los nuevos).
- [ ] **Step 5:** commit `feat: clave de repo de git, fijar y color en el registro de sesiones`.

### Task 2: `SidebarLayout` — orden de la barra, anidado y arrastre

**Files:**
- Create: `Packages/TallerCore/Sources/TallerCore/SidebarLayout.swift`
- Test: `Packages/TallerCore/Tests/TallerCoreTests/SidebarLayoutTests.swift`

**Interfaces:**
- Produces:

```swift
public struct SidebarEntry: Equatable, Sendable {
    public let id: UUID
    public let pinned: Bool
    public let repoKey: String?
    public init(id: UUID, pinned: Bool, repoKey: String?)
}
public enum SidebarBlock: Equatable, Sendable { case pinned, others }
public struct SidebarRow: Equatable, Sendable {
    public let id: UUID
    public let block: SidebarBlock
    public let isChild: Bool      // sangría de nivel 1
    public let groupKey: String?  // repoKey solo si su grupo tiene ≥ 2 sesiones en el bloque
    public let childCount: Int    // en la cabeza de grupo, nº de hijas; 0 en las demás
    public let isHidden: Bool     // hija de un grupo plegado
}
public enum SidebarLayout {
    /// Orden de la barra (spec, "Orden visible"): fijadas y luego el resto; dentro de cada bloque,
    /// cada sesión cuyo repo ya apareció va detrás de la primera de su repo y de sus hermanas
    /// anteriores. Incluye ocultas y sesiones en espera, en su sitio.
    public static func rows(_ entries: [SidebarEntry], collapsed: Set<String>) -> [SidebarRow]
    /// Ids con número ⌘1…⌘9, en orden: las filas no ocultas (las que esperan incluidas).
    public static func numbered(_ rows: [SidebarRow]) -> [UUID]
    /// Lo que pinta un bloque: sin ocultas ni en espera. Si la cabeza de un grupo está en espera,
    /// la primera hija que quede pasa a cabeza (isChild false, childCount = hijas restantes;
    /// si quedan 0, sin groupKey).
    public static func displayRows(_ rows: [SidebarRow], block: SidebarBlock, waiting: Set<UUID>) -> [SidebarRow]
    /// Nuevo orden completo (todas las filas, ocultas incluidas) al soltar `moving` sobre `target`,
    /// listo para `SessionRegistry.reorder(to:)`. `nil` si no se permite (spec, "Arrastrar").
    public static func reorder(moving: UUID, onto target: UUID, rows: [SidebarRow]) -> [UUID]?
}
```

Reglas de `reorder` (todas en el mismo bloque; distinto bloque → `nil`; misma fila → `nil`):
- `moving` es cabeza de grupo → se mueve el grupo entero. El destino efectivo es el grupo de `target` (o `target` si va suelta): el bloque movido queda antes de él si sube, después de él (y de sus hijas) si baja.
- `moving` es hija y `target` es del mismo grupo → se reordena dentro del grupo (ocupa el sitio de `target`, antes si sube, después si baja). Si queda la primera, es la nueva cabeza (sale sola del orden siguiente).
- `moving` es hija y `target` es de otro grupo o suelta → `nil`.
- `moving` suelta → como una cabeza de grupo de una sola sesión.

- [ ] **Step 1: Tests que fallan** (ids `a…f`, claves `"r1"`, `"r2"`):
  - `sinGitNadaSeAnida`: tres entradas con `repoKey: nil` → orden igual, ninguna `isChild`, `groupKey` nil.
  - `lasDelMismoRepoCuelganDeLaPrimera`: `[a r1, b r2, c r1, d r1]` → orden `[a, c, d, b]`; `c` y `d` `isChild`; `a.childCount == 2`; `b.groupKey == nil`.
  - `fijadasVanPrimeroYNoSeAnidanConLasDelOtroBloque`: `[a r1, b r1 pinned]` → `[b, a]`, ninguna hija.
  - `plegarOcultaHijasYLasQuitaDeLosNumeros`: collapsed `["r1"]` → `c`, `d` `isHidden`; `numbered == [a, b]`.
  - `losNumerosNoCambianAlEsperar`: `numbered` no depende de `waiting` (comprueba que `displayRows` con `waiting: [a]` excluye `a` y `numbered(rows)` sigue empezando por `a`).
  - `madreEnEsperaLaPrimeraHijaHaceDeCabeza`: `[a r1, c r1, d r1]`, waiting `[a]` → `displayRows` `[c, d]`, `c.isChild == false`, `c.childCount == 1`, `d.isChild == true`.
  - `madreEnEsperaYGrupoPlegadoMuestraLaCabezaConElResto`: igual pero collapsed `["r1"]` → `displayRows == [c]` con `childCount == 1` y `isHidden == false`.
  - `alCerrarLaMadreLaSiguienteEsCabeza`: `rows` sin `a` → `c` cabeza; con solo `c` → sin `groupKey` ni `isChild`.
  - `arrastrarCabezaMueveElGrupo`: `[a r1, c r1, b r2]`, `reorder(moving: b, onto: a)` → `[b, a, c]`; `reorder(moving: a, onto: b)` → `[b, a, c]`.
  - `arrastrarHijaDentroDeSuGrupo`: `[a r1, c r1, d r1]`, `reorder(moving: d, onto: c)` → `[a, d, c]`; `reorder(moving: c, onto: a)` → `[c, a, d]`.
  - `hijaFueraDeSuGrupoNoSeMueve`: `reorder(moving: c, onto: b) == nil`.
  - `entreBloquesNoSeMueve`: fijada sobre no fijada → `nil`.
  - `sueltaSobreHijaVaAntesODespuesDelGrupo`: `[b r2, a r1, c r1]`, `reorder(moving: b, onto: c)` → `[a, c, b]`.
- [ ] **Step 2:** tests → FAIL.
- [ ] **Step 3:** implementar.
- [ ] **Step 4:** tests → PASS.
- [ ] **Step 5:** commit `feat: orden de la barra lateral con sesiones anidadas por repo y fijadas`.

### Task 3: Catálogo de atajos y ancho de la barra

**Files:**
- Create: `Packages/TallerCore/Sources/TallerCore/KeyboardShortcuts.swift`
- Test: `Packages/TallerCore/Tests/TallerCoreTests/KeyboardShortcutsTests.swift`

**Interfaces:**
- Produces:

```swift
public struct ShortcutItem: Equatable, Sendable { public let title: String; public let keys: String }
public struct ShortcutGroup: Equatable, Sendable { public let title: String; public let items: [ShortcutItem] }
public enum KeyboardShortcutCatalog {
    public static let groups: [ShortcutGroup]   // Sesiones, Ventana, Terminal, Ayuda (spec §2)
}
public enum SidebarWidth {
    public static let minimum = 220.0, maximum = 420.0, standard = 272.0
    public static func clamped(_ width: Double) -> Double
}
```

`groups` contiene exactamente las combinaciones del spec §2 (títulos en español como en los menús de `TallerApp.swift`; `keys` con símbolos, p. ej. `"⌃⌘S"`, `"⌘1 … ⌘9"`, `"⌘-clic"`). Antes de escribirlo, repasa `Taller/TallerApp.swift` y `AppActions` por si hay atajos que el spec no nombra y añádelos.

- [ ] **Step 1: Tests que fallan**: `atajosSinDuplicados` (ningún `keys` repetido en todo el catálogo), `cuatroGruposConContenido` (títulos `["Sesiones", "Ventana", "Terminal", "Ayuda"]`, ninguno vacío), `incluyePlegarYAtajos` (aparecen `"⌃⌘S"` y `"⌘/"`), `anchoSeLimita` (`clamped(100) == 220`, `clamped(500) == 420`, `clamped(300) == 300`).
- [ ] **Step 2–4:** FAIL → implementar → PASS.
- [ ] **Step 5:** commit `feat: catálogo de atajos de teclado y límites del ancho de la barra`.

### Task 4: AppModel — orden de la barra, grupos plegados, fijar y color

**Files:**
- Modify: `Taller/Model/SessionModel.swift` (añadir `var repoKey: String?`)
- Modify: `Taller/Model/AppModel.swift`, `Taller/Model/AppModel+Monitoring.swift`
- Modify: `Taller/UI/AppActions.swift`

**Interfaces:**
- Consumes: Tareas 1 y 2.
- Produces (usado por las Tareas 5–7):
  - `AppModel.sidebarRows: [SidebarRow]` — `SidebarLayout.rows` con entradas `(id, record.pinned, session.repoKey)` en orden del registro y `collapsedGroups`.
  - `AppModel.collapsedGroups: Set<String>` guardado en `UserDefaults` bajo `"collapsedSidebarGroups"` (array de strings).
  - `AppModel.toggleGroup(_ key: String)` — pliega/despliega; al plegar, si la seleccionada o la secundaria queda oculta, selecciona la cabeza del grupo (vía `select`).
  - `AppModel.setPinned(_ pinned: Bool, for id: UUID)`, `AppModel.setColor(_ index: Int?, for id: UUID)` — actualizan el registro, `save()`.
  - `AppModel.colorIndex(for id: UUID) -> Int?`, `AppModel.isPinned(_ id: UUID) -> Bool`.
  - `AppModel.move(_ moving: UUID, onto target: UUID)` pasa a usar `SidebarLayout.reorder` + `registry.reorder(to:)`, y reordena `sessions` igual.
  - `shortcutNumber(for:)` = posición en `SidebarLayout.numbered(sidebarRows)` + 1 si < 9.
  - El `order` privado: `sidebarRows.map(\.id)` para `nextWaiting`; para `secondary`/`secondaryAfterSelecting` se pasa `numbered(sidebarRows)`.
  - `select(_:)`: si la fila de `id` está oculta, quita su `groupKey` de `collapsedGroups` antes de seleccionar.
  - `refreshRepoKey(_ id: UUID)`: `GitInspector.repoKey(at:)` y asigna `session.repoKey`. Se llama para todas las sesiones al cargar (`init`) y al añadir una; además `refreshGit` copia `info.commonDir` a `repoKey` cuando llega.
- [ ] **Step 1:** implementar lo anterior. `AppActions.selectNumber` ya usa `model.shortcutNumber`, no lo toques.
- [ ] **Step 2:** compilar (comando de Global Constraints) → `BUILD SUCCEEDED`, sin warnings nuevos de concurrencia.
- [ ] **Step 3:** `swift test --package-path Packages/TallerCore` → PASS.
- [ ] **Step 4:** commit `feat: la barra lateral ordena por repo y fijadas, también en ⌘1…⌘9 y el panel secundario`.

### Task 5: Vistas de la barra — bloques, filas hijas, plegar grupo, fijar y color

**Files:**
- Modify: `Taller/UI/SidebarView.swift`, `Taller/UI/SessionRow.swift`, `Taller/UI/Theme.swift`, `Taller/UI/SessionToolbar.swift`, `Taller/UI/PaneView.swift` (`PaneHeader`), `Taller/TallerApp.swift` (menú Sesión)

**Interfaces:**
- Consumes: Tarea 4.
- Produces: `RepoAvatarView(name:size:colorIndex:)` (nuevo parámetro `var colorIndex: Int? = nil`); `Theme.avatar(for name: String, colorIndex: Int?) -> AvatarColors`; `Theme.avatarColorNames: [String]` = `["Azul", "Turquesa", "Violeta", "Ámbar", "Rosa", "Verde"]` (mismo orden que `avatarPalette`).

- [ ] **Step 1:** `SidebarView`: bloques *Fijadas* (si hay) y *Sesiones* con `SidebarLayout.displayRows(model.sidebarRows, block:, waiting:)`; *Necesitan tu atención* igual que hoy. El arrastre usa `model.move(_:onto:)` en ambos bloques.
- [ ] **Step 2:** `SessionRow` recibe la `SidebarRow`: hija con 18 pt de sangría, avatar de 18 pt y rama en la segunda línea (`secondaryText`) y tema en la tercera; cabeza con `childCount > 0` muestra `chevron.right`/`chevron.down` (visible al pasar el ratón o si está plegado) que llama `model.toggleGroup`, y `+N` en `mutedText` si está plegado. El avatar usa `colorIndex`.
- [ ] **Step 3:** menú contextual de la fila y menú *Sesión*: *Fijar arriba* / *Dejar de fijar*; submenú *Color* con *Automático* y los seis nombres, marca (`Toggle`/check) en el actual.
- [ ] **Step 4:** avatar de 16 pt delante del nombre en `SessionToolbar` y de 14 pt en `PaneHeader`, ambos con `colorIndex`.
- [ ] **Step 5:** compilar → `BUILD SUCCEEDED`.
- [ ] **Step 6:** commit `feat: sesiones anidadas, fijadas y con color en la barra lateral`.

### Task 6: Plegar y redimensionar la barra

**Files:**
- Modify: `Taller/UI/WindowState.swift`, `Taller/UI/RootView.swift`, `Taller/UI/SessionToolbar.swift`, `Taller/UI/PaneView.swift` (`PaneArea`), `Taller/UI/AppActions.swift`, `Taller/TallerApp.swift`

**Interfaces:**
- Consumes: `SidebarWidth` (Tarea 3).
- Produces: `WindowState.sidebarCollapsed: Bool` y `WindowState.sidebarWidth: Double` (persistidos en `UserDefaults` `"sidebarCollapsed"`, `"sidebarWidth"`, ancho siempre pasado por `SidebarWidth.clamped`); `WindowState.sidebarResizing: Bool`; `AppActions.toggleSidebar()`.

- [ ] **Step 1:** `RootView`: la barra usa `window.sidebarWidth`; plegada no se pinta (`if !collapsed`) con transición `.move(edge: .leading)` y animación de 0,2 s.
- [ ] **Step 2:** asa de arrastre de 6 pt sobre el borde derecho, cursor `NSCursor.resizeLeftRight`, `DragGesture` que pone `sidebarResizing = true` mientras arrastra; doble clic → `SidebarWidth.standard`.
- [ ] **Step 3:** PTY: mientras `sidebarResizing` (también durante la animación de plegar: ponlo a `true` y a `false` al acabar con `withAnimation(...){ } completion:`), `PaneArea` sigue usando el último tamaño que tenía en vez de `proxy.size`, y lo actualiza al volver a `false`. Así la terminal se redimensiona una vez por gesto.
- [ ] **Step 4:** Visualización › *Ocultar barra lateral* / *Mostrar barra lateral*, ⌃⌘S (`.keyboardShortcut("s", modifiers: [.command, .control])`). Botón `sidebar.left` en `SessionToolbar` a la izquierda del nombre; con la barra plegada, `SessionToolbar` (y el hueco cuando no hay sesión) deja 78 pt a la izquierda para los botones de la ventana.
- [ ] **Step 5:** compilar → `BUILD SUCCEEDED`.
- [ ] **Step 6:** commit `feat: plegar la barra lateral con ⌃⌘S y ajustar su ancho arrastrando el borde`.

### Task 7: Hoja de atajos ⌘/ y pantalla vacía

**Files:**
- Create: `Taller/UI/ShortcutsSheet.swift`
- Modify: `Taller/UI/WindowState.swift` (`var shortcutsOpen = false`), `Taller/UI/RootView.swift`, `Taller/UI/AppActions.swift`, `Taller/UI/CommandPalette.swift`, `Taller/UI/PaneView.swift` (`emptyState`), `Taller/TallerApp.swift`

**Interfaces:**
- Consumes: `KeyboardShortcutCatalog` (Tarea 3), `model.recentPaths`, el camino de abrir carpeta que ya usa `NewSessionPalette` (busca la llamada a `model.open…`/`actions.open…` allí y reutilízala).
- Produces: `AppActions.toggleShortcuts()`.

- [ ] **Step 1:** `ShortcutsSheet`: capa como `CommandPalette` (scrim, tarjeta `paletteBackground`, Esc y clic fuera cierran), dos columnas con los grupos del catálogo, teclas en `Theme.mono`. `AppActions.dismissOverlays` también la cierra.
- [ ] **Step 2:** Ayuda › *Atajos de teclado* ⌘/ (`CommandGroup(replacing: .help)` o `after: .help`; conserva lo que haya). Entrada *Atajos de teclado* en ⌘K (nuevo caso `.shortcuts` en `CommandPalette.Entry`).
- [ ] **Step 3:** pantalla vacía (spec §4): hasta 6 `recentPaths` que existan en disco, filas planas con `RepoAvatarView` de 22 pt, nombre y ruta con `~` (`NSString.abbreviatingWithTildeInPath`), clic abre la sesión; botón *Nueva sesión…* con `⌘N` en la etiqueta; enlace *Ver atajos ⌘/*. Sin recientes: texto actual + botón + enlace.
- [ ] **Step 4:** `xcodegen generate` y compilar → `BUILD SUCCEEDED`.
- [ ] **Step 5:** commit `feat: hoja de atajos con ⌘/ y carpetas recientes en la pantalla vacía`.

### Task 8: Comprobación final

**Files:**
- Modify: `docs/checklist-manual.md`

- [ ] **Step 1:** añadir a la lista manual una sección *Barra lateral (v1.9)* con los casos del spec §Pruebas y los cinco de Review Focus.
- [ ] **Step 2:** `swift test --package-path Packages/TallerCore` → PASS; compilación Debug → `BUILD SUCCEEDED`.
- [ ] **Step 3:** si hay forma de lanzar la app (computer use o `scripts/install.sh` lo decide el usuario), recorrer: plegar/desplegar con una sesión trabajando, worktree anidado, fijar y ⌘1…⌘9, plegar grupo con la hija seleccionada, color, ⌘/, pantalla vacía.
- [ ] **Step 4:** commit `docs: comprobaciones manuales de la barra lateral`.
