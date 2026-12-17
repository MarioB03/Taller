# Ruta navegable en «Abrir proyecto» — plan de implementación

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Sustituir la carpeta raíz fija de Ajustes por una «carpeta actual» por la que el usuario se mueve con una ruta pinchable en la barra lateral, y que ⌘N y «Otra carpeta…» partan de ella.

**Architecture:** La lógica pura (carpeta actual guardada, migración desde la raíz antigua, subir al antecesor que exista, trozos de la ruta y su colapso) va en `TallerCore/BrowseLocation.swift` con tests. La vista (`PathBar`) es SwiftUI con `Menu` nativos; su contenido se precarga fuera del hilo principal en `ProjectsTreeModel`. La carpeta actual se guarda en UserDefaults (`browseFolder`) y la leen la barra lateral, ⌘N y el panel del Finder.

**Tech Stack:** Swift 6, SwiftUI + AppKit, Swift Testing, XcodeGen.

**Spec:** `docs/superpowers/specs/2026-12-17-ruta-barra-lateral-design.md`

## Global Constraints

- Sin red y sin escribir en `~/.claude`.
- Toda lectura de carpetas, fuera del hilo principal (`Task.detached`, como `FolderTree.level`).
- Lógica decidible sin pantalla, en `TallerCore` y con tests; `Taller/` no lleva tests y se prueba a mano.
- Estilo de la barra: sin cajas con borde ni colores nuevos; hover con `hoverHighlight`, colores de `Theme`.
- Ficheros nuevos en `Taller/` exigen `xcodegen generate`.
- Textos en español: «Entrar en una subcarpeta», «Entrar en…», «Recientes», «Otra carpeta…».
- Commits con prefijo `feat:`/`refactor:`/`docs:`/`test:` y **sin** trailer de coautoría.

## Decisión que aclara el spec

El spec dice que pinchar un trozo abre «las carpetas hermanas de ese nivel (la actual marcada con ✓)». Se concreta así: el menú del trozo X lista las carpetas de la **madre de X**, con X marcada con ✓; elegir cualquiera (también X) lleva ahí, así que es también la forma de subir. **Excepción:** el primer trozo (`⌂` o `/`) no abre menú, lleva directo a `~` o `/`. Todos los menús de trozo terminan con «Recientes» y «Otra carpeta…».

## Review Focus

1. Carpeta actual borrada o desmontada mientras Taller está cerrado: arranca en el primer antecesor que exista, nunca en una carpeta vacía de error.
2. Carpeta fuera de `~` (p. ej. `/Volumes/Disco/proy`): la ruta empieza en `/`, no en `⌂`.
3. Usuario con raíz antigua personalizada (`projectsRoot`): la primera vez aparece justo ahí.
4. Ruta muy profunda en una barra estrecha: casa y último trozo siempre visibles, intermedios en `…`.
5. Carpeta con ruta que lleva `~` dentro del nombre o una casa con symlink (`/Users/x` vs `/private/...`): los trozos no se duplican ni se pierde la casa.

---

### Task 1: `BrowseLocation` en TallerCore

**Files:**
- Create: `Packages/TallerCore/Sources/TallerCore/BrowseLocation.swift`
- Test: `Packages/TallerCore/Tests/TallerCoreTests/BrowseLocationTests.swift`

**Interfaces:**
- Consumes: `ProjectFolders.root(stored:)`, `ProjectFolders.rootKey`, `ProjectFolders.defaultRoot`, `SessionRegistry.normalize(_:)`.
- Produces:
  - `public enum BrowseLocation`
  - `public static let key = "browseFolder"`
  - `public static func nearestExisting(_ path: String, isDirectory: (String) -> Bool) -> String` — `path` si es carpeta; si no, sube hasta el primer antecesor que lo sea; en último caso `"/"`.
  - `public static func initial(stored: String?, legacyRoot: String?, home: String, isDirectory: (String) -> Bool) -> String` — orden: `stored` (normalizado; si no existe, `nearestExisting`) → `legacyRoot` no vacío vía `ProjectFolders.root(stored:)` (si no existe, `nearestExisting`) → `home + "/Desarrollo"` si existe → `home`.
  - `public static func current(defaults: UserDefaults = .standard) -> URL` — `initial` con `defaults.string(forKey: key)`, `defaults.string(forKey: ProjectFolders.rootKey)`, `NSHomeDirectory()` y `FileManager`.
  - `public static func save(_ url: URL, defaults: UserDefaults = .standard)`
  - `public struct PathCrumb: Equatable, Sendable { public let name: String; public let path: String; public let isRoot: Bool }` — `isRoot` en el primer trozo (`~` o `/`).
  - `public static func crumbs(for path: String, home: String) -> [PathCrumb]` — dentro de `home` (también `home` mismo): primero `PathCrumb(name: "~", path: home, isRoot: true)` y luego un trozo por componente; fuera: primero `("/", "/", true)`. Compara `home` por componentes, no por prefijo de texto (`/Users/ana2` no está dentro de `/Users/ana`).
  - `public enum CrumbSlot: Equatable, Sendable { case crumb(PathCrumb); case ellipsis([PathCrumb]) }`
  - `public static func collapse(_ crumbs: [PathCrumb], maxVisible: Int = 4) -> [CrumbSlot]` — si caben, todos; si no, el primero, `.ellipsis` con los ocultos y los últimos `maxVisible - 2`.

- [ ] **Step 1: Escribir los tests que fallan**

```swift
@Suite("BrowseLocation")
struct BrowseLocationTests {
    let home = "/Users/ana"
    func dirs(_ set: Set<String>) -> (String) -> Bool { { set.contains($0) } }

    @Test func subeAlPrimerAntecesorQueExiste() {
        #expect(BrowseLocation.nearestExisting("/Users/ana/a/b/c", isDirectory: dirs(["/Users/ana/a", "/Users/ana", "/"])) == "/Users/ana/a")
        #expect(BrowseLocation.nearestExisting("/Volumes/X/p", isDirectory: dirs(["/"])) == "/")
    }
    @Test func inicialPrefiereLaGuardada() {
        #expect(BrowseLocation.initial(stored: "/Users/ana/Documents", legacyRoot: "/Users/ana/Otra", home: home,
            isDirectory: dirs(["/Users/ana/Documents", "/Users/ana/Otra"])) == "/Users/ana/Documents")
    }
    @Test func inicialGuardadaBorradaSubeAlAntecesor() {
        #expect(BrowseLocation.initial(stored: "/Users/ana/x/borrada", legacyRoot: nil, home: home,
            isDirectory: dirs(["/Users/ana/x", "/Users/ana", "/"])) == "/Users/ana/x")
    }
    @Test func inicialMigraLaRaizAntigua() {
        #expect(BrowseLocation.initial(stored: nil, legacyRoot: "~/Proyectos", home: home,
            isDirectory: dirs(["\(NSHomeDirectory())/Proyectos"])) == "\(NSHomeDirectory())/Proyectos")
    }
    @Test(arguments: [nil, ""] as [String?])
    func inicialSinNadaEsDesarrolloOCasa(_ legacy: String?) {
        #expect(BrowseLocation.initial(stored: nil, legacyRoot: legacy, home: home, isDirectory: dirs(["/Users/ana/Desarrollo"])) == "/Users/ana/Desarrollo")
        #expect(BrowseLocation.initial(stored: nil, legacyRoot: legacy, home: home, isDirectory: dirs([])) == home)
    }
    @Test func trozosDentroDeCasa() {
        #expect(BrowseLocation.crumbs(for: "/Users/ana/Desarrollo/personal", home: home).map(\.name) == ["~", "Desarrollo", "personal"])
        #expect(BrowseLocation.crumbs(for: "/Users/ana/Desarrollo/personal", home: home)[1].path == "/Users/ana/Desarrollo")
        #expect(BrowseLocation.crumbs(for: home, home: home).map(\.name) == ["~"])
    }
    @Test func trozosFueraDeCasaEmpiezanEnRaiz() {
        let c = BrowseLocation.crumbs(for: "/Volumes/Disco/proy", home: home)
        #expect(c.map(\.name) == ["/", "Volumes", "Disco", "proy"])
        #expect(c[0].isRoot && !c[1].isRoot)
        #expect(BrowseLocation.crumbs(for: "/Users/ana2/x", home: home).first?.name == "/")
    }
    @Test func colapsaLosDelMedio() {
        let c = BrowseLocation.crumbs(for: "/Users/ana/a/b/c/d", home: home)   // ~ a b c d
        #expect(BrowseLocation.collapse(c, maxVisible: 4) == [.crumb(c[0]), .ellipsis([c[1], c[2]]), .crumb(c[3]), .crumb(c[4])])
        #expect(BrowseLocation.collapse(Array(c.prefix(3)), maxVisible: 4) == c.prefix(3).map { .crumb($0) })
    }
    @Test func guardaYLeeDeDefaults() throws {
        let d = try #require(UserDefaults(suiteName: UUID().uuidString))
        let tmp = FileManager.default.temporaryDirectory.resolvingSymlinksInPath()
        BrowseLocation.save(tmp, defaults: d)
        #expect(BrowseLocation.current(defaults: d).path == tmp.path)
    }
}
```

- [ ] **Step 2:** `swift test --package-path Packages/TallerCore --filter BrowseLocation` → falla: `BrowseLocation` no existe.
- [ ] **Step 3:** Implementar `BrowseLocation.swift` con las firmas de arriba. `crumbs` trabaja sobre `(path as NSString).pathComponents`.
- [ ] **Step 4:** El mismo comando → PASS.
- [ ] **Step 5:** Commit `feat: carpeta actual navegable (BrowseLocation) en TallerCore`.

---

### Task 2: Quitar la raíz de Ajustes; ⌘N y Finder parten de la carpeta actual

**Files:**
- Modify: `Packages/TallerCore/Sources/TallerCore/ProjectFolders.swift` — quitar `root(defaults:)` e `isDefaultRoot`. Se quedan `rootKey`, `root(stored:)` y `defaultRoot`, que ahora solo usa la migración; sus doc comments lo dicen así.
- Modify: `Packages/TallerCore/Tests/TallerCoreTests/ProjectFoldersTests.swift` — quitar `raizLeidaDeUserDefaults` y `esLaRaizPorDefectoAunqueSeEscribaDeOtraForma`.
- Modify: `Taller/UI/SettingsView.swift` — quitar la sección «Carpeta de proyectos», `projectsRoot` y `chooseProjectsRoot`.
- Modify: `Taller/UI/NewSessionPalette+Carga.swift` — `load()` y `scan()` usan `BrowseLocation.current()` en vez de `ProjectFolders.root()`; los comentarios dicen «carpeta actual» en vez de «raíz de Ajustes».
- Modify: `Taller/UI/NewSessionPalette.swift` — los comentarios que hablan de la raíz de Ajustes.
- Modify: `Taller/UI/AppActions.swift` — `panel.directoryURL = BrowseLocation.current()`.
- Modify: `Taller/UI/ProjectsSection.swift` — `root` sale de `BrowseLocation` (ver Task 3; aquí basta con que compile: `@AppStorage(BrowseLocation.key) private var storedFolder = ""`, y `root` = `BrowseLocation.current()` recalculado cuando cambia `storedFolder`).

**Interfaces:**
- Consumes: `BrowseLocation.current()`, `BrowseLocation.key` (Task 1).

- [ ] **Step 1:** Hacer los cambios.
- [ ] **Step 2:** `grep -rn "ProjectFolders.root()\|isDefaultRoot\|projectsRoot" Taller Packages` → solo queda `ProjectFolders.root(stored:)` dentro de `BrowseLocation`.
- [ ] **Step 3:** `swift test --package-path Packages/TallerCore` → PASS; `xcodebuild -project Taller.xcodeproj -scheme Taller build` → BUILD SUCCEEDED.
- [ ] **Step 4:** Commit `refactor: la carpeta raíz de Ajustes da paso a la carpeta actual`.

---

### Task 3: `PathBar` en la barra lateral

**Files:**
- Create: `Taller/UI/PathBar.swift`
- Modify: `Taller/UI/ProjectsSection.swift`
- Modify: `docs/checklist-manual.md` — sustituir las tres líneas de «Ajustes › Carpeta de proyectos» (35, 36 y 50) por las comprobaciones de abajo.
- Run: `xcodegen generate`

**Interfaces:**
- Consumes: `BrowseLocation.crumbs/collapse/save/current/nearestExisting`, `PathCrumb`, `CrumbSlot` (Task 1); `FolderTree.level(atPath:)`; `RepoAvatarView`; `actions.openOtherFolder(kind:)`.
- Produces:
  - En `ProjectsTreeModel`: `private(set) var siblings: [String: [ProjectFolder]]` (ruta de la madre → sus carpetas). Se rellena en `show(root:)` con un `FolderTree.level` por cada trozo no raíz (su madre), fuera del hilo principal, y respeta `generation`. Las ramas se mezclan en `branches`.
  - `struct PathBar: View` con `folder: URL`, `subfolders: [ProjectFolder]` (= `tree.roots`), `siblings: [String: [ProjectFolder]]`, `branches: [String: String]`, `recents: [String]`, `onGo: (URL) -> Void`, `onOther: () -> Void`.

Comportamiento (copiado del spec y del apartado «Decisión que aclara el spec»):

- Cápsula: alto 28, fondo `Color.white.opacity(0.045)` (o el equivalente en `Theme` que se adapte al tema claro), radio 8, margen horizontal 10, sin borde.
- Trozos con `BrowseLocation.collapse(crumbs, maxVisible: 4)`. Separador `chevron.right` 9 pt, `Theme.tertiaryText`. El último va en negrita y `Theme.primaryText`; el resto, en `Theme.secondaryText` con `hoverHighlight`. El trozo raíz es `house` (dentro de casa) o `/`, y lleva directo con `onGo`.
- Un trozo no raíz es un `Menu` (`.menuStyle(.borderlessButton)`, `.menuIndicator(.hidden)`) con las carpetas de `siblings[madre]`; la suya lleva ✓ (`Toggle`, o `Button` con `Label` y `checkmark`). Después, `Divider`, la sección «Recientes» con las rutas abreviadas (`ProjectFolders.displayPath`), `Divider` y «Otra carpeta…» → `onOther`. `…` es un `Menu` con los trozos ocultos; elegir uno lleva a él.
- A la derecha, `Spacer` y el botón de entrar: un `Menu` con la etiqueta `Image(systemName: "folder")` más `chevron.down` de 8 pt. Ayuda «Entrar en una subcarpeta». Contenido: título «Entrar en…» (`Section`) y `subfolders`; los repos con su rama a la derecha del nombre. Deshabilitado si `subfolders` está vacío.
- `onGo(url)`: `BrowseLocation.save(url)`. `ProjectsSection` reacciona al cambio de `storedFolder` con `tree.show(root:)`; al cambiar de raíz, `show` ya pliega lo desplegado.
- Al recuperar una carpeta que ya no existe (`.task`, al abrir la sección o al volver a la app), si `BrowseLocation.current()` difiere de lo guardado, se guarda la buena.
- En `ProjectsSection`, el texto de ayuda y de accesibilidad de la cabecera usa la carpeta actual. El texto «Sin carpetas» dice «Esta carpeta no tiene subcarpetas», sin mencionar Ajustes.
- Accesibilidad: cada trozo, «Ir a <nombre>»; el botón, «Entrar en una subcarpeta de <nombre>».

- [ ] **Step 1:** Precarga de `siblings` en `ProjectsTreeModel`.
- [ ] **Step 2:** `PathBar.swift` según lo de arriba, y meterla en `ProjectsSection.content` encima del árbol, también cuando el árbol está vacío o cargando.
- [ ] **Step 3:** `xcodegen generate && xcodebuild -project Taller.xcodeproj -scheme Taller build` → BUILD SUCCEEDED.
- [ ] **Step 4:** Añadir a `docs/checklist-manual.md`:
  - Barra lateral › Abrir proyecto: el botón de carpeta abre «Entrar en…»; elegir una carpeta cambia la ruta y el árbol.
  - Pinchar un trozo intermedio muestra sus hermanas con ✓; elegir la marcada sube; ⌂ va a `~`.
  - Fuera de `~` (p. ej. `/Volumes/...`), la ruta empieza en `/`.
  - Ruta de más de 4 trozos: aparece `…` y su menú lleva a los ocultos.
  - Cerrar Taller, borrar la carpeta actual y reabrir: aparece la madre.
  - Primera vez con un `projectsRoot` antiguo: empieza en él.
  - ⌘N lista la carpeta actual y «Otra carpeta…» abre el Finder ahí.
  - Ajustes ya no tiene «Carpeta de proyectos».
- [ ] **Step 5:** Commit `feat: ruta navegable en Abrir proyecto`.

---

### Task 4: Verificación final

- [ ] `swift test --package-path Packages/TallerCore` → todo PASS.
- [ ] `xcodebuild -project Taller.xcodeproj -scheme Taller build` → BUILD SUCCEEDED.
- [ ] `git diff develop --stat`: solo los ficheros de las Tasks 1–3 y el checklist.
- [ ] Decir al usuario qué queda sin probar a mano (todo el checklist nuevo).
