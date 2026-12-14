# Visor de ficheros — plan de implementación

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** ⌘clic en una ruta de la terminal abre a la derecha un panel de solo lectura con el
fichero (texto) o el listado de la carpeta, navegable; ⌘⌥clic conserva el comportamiento de hoy.

**Architecture:** La lógica sin pantalla (clasificar contenido, listar carpeta, historial de
navegación, ruta visible) va en `TallerCore` con tests. La app añade un `FileViewerModel`
(`@Observable`, lee fuera del hilo principal), un panel `FileViewerPanel` en el hueco derecho
que hoy ocupa `ChangesPanel`, y el hueco pasa de `changesOpen: Bool` a un enum. La terminal
avisa del clic con una `Notification` que recoge `RootView` (la terminal no conoce la ventana).

**Tech Stack:** Swift 6, SwiftUI, SwiftTerm, Swift Testing, XcodeGen.

**Spec:** `docs/superpowers/specs/2026-12-14-visor-ficheros-design.md`

## Global Constraints

- macOS 14+. Código de la app sin tests (se prueba a mano); lo decidible sin pantalla, en `TallerCore` con tests.
- Solo lectura: nada se escribe, crea ni ejecuta. *Abrir en editor* pasa siempre por `FileOpenPolicy` (vía `TerminalFileOpener.open`).
- Límite de tamaño: **2 MB** (`2 * 1024 * 1024` bytes); más grande → aviso, no se lee.
- Binario: hay un byte `0x00` en los primeros 8 KB o el contenido no decodifica como UTF-8.
- Ancho del panel: el de `ChangesPanel.width` (420 pt); misma colocación (al lado o superpuesto) y animación (`animatePanels`).
- Listado: carpetas primero, luego ficheros; orden por nombre sin distinguir mayúsculas (`localizedStandardCompare`); incluye ocultos.
- Textos de interfaz en español. Commits con prefijo `feat:`/`test:`/`refactor:`, sin trailer de coautoría.
- Proyecto generado con `xcodegen generate` (los ficheros nuevos bajo `Taller/` entran solos).

## Review Focus

- Línea pedida mayor que el número de líneas (`App.swift:900` en un fichero de 40): no debe fallar; se va a la última. → test en Task 1 (`targetLine`).
- Fichero vacío: se ve vacío, no "binario" ni error. → test en Task 1.
- Saltos de línea CRLF: no deben dejar `\r` visibles al final. → test en Task 1.
- Carpeta sin permiso de lectura o borrada entre el clic y la lectura: mensaje "No se puede leer", no un listado vacío engañoso. → test en Task 1 (`DirectoryListing.entries` lanza).
- Volver *Atrás* después de *Subir* desde un fichero: el historial no se pierde ni duplica la entrada actual. → test en Task 2.

---

### Task 1: Lectura de ficheros y carpetas en TallerCore

**Files:**
- Create: `Packages/TallerCore/Sources/TallerCore/FilePreview.swift`
- Test: `Packages/TallerCore/Tests/TallerCoreTests/FilePreviewTests.swift`

**Interfaces:**
- Produces:
  - `public enum FilePreview` con `public static let maxBytes = 2 * 1024 * 1024`.
  - `public enum FilePreview.Content: Equatable, Sendable { case text([String]), binary, tooLarge(bytes: Int), unreadable }`
  - `public static func classify(_ data: Data) -> Content` — sin disco: binario si `0x00` en los primeros 8192 bytes o no es UTF-8; si no, líneas partidas por `\n` quitando un `\r` final de cada una. Datos vacíos → `.text([""])`.
  - `public static func load(path: String) -> Content` — tamaño con `FileManager.attributesOfItem`; `> maxBytes` → `.tooLarge`; error de lectura → `.unreadable`; si no, `classify`.
  - `public static func targetLine(_ line: Int?, lineCount: Int) -> Int?` — `nil` si `line` es `nil` o `lineCount == 0`; si no, `min(max(line, 1), lineCount)`.
  - `public static func displayPath(_ path: String, base: String?) -> String` — relativa a `base` si cuelga de ella (`base + "/"` prefijo), `~/…` si cuelga del home (`NSHomeDirectory()`), absoluta si no. Igual a `base` → `"."`.
  - `public struct DirectoryEntry: Equatable, Sendable { public var name: String; public var path: String; public var isDirectory: Bool }`
  - `public enum DirectoryListing { public static func entries(atPath: String) throws -> [DirectoryEntry]; public static func sorted(_ entries: [DirectoryEntry]) -> [DirectoryEntry] }` — `entries` usa `contentsOfDirectory` (lanza si no se puede leer) y `isDirectory` sigue enlaces simbólicos (`fileExists(atPath:isDirectory:)`); `sorted` es la regla pura.

- [ ] **Step 1: Write the failing tests** (`@Suite struct FilePreviewTests`)

```swift
@Test func textoSePartePorLineasSinCR() {
    #expect(FilePreview.classify(Data("a\r\nb\nc".utf8)) == .text(["a", "b", "c"]))
}
@Test func vacioEsTextoDeUnaLinea() { #expect(FilePreview.classify(Data()) == .text([""])) }
@Test func byteNuloEsBinario() { #expect(FilePreview.classify(Data([0x41, 0x00, 0x42])) == .binary) }
@Test func noUTF8EsBinario() { #expect(FilePreview.classify(Data([0xFF, 0xFE, 0x41])) == .binary) }
@Test func demasiadoGrande() throws {
    // fichero temporal de maxBytes + 1
    #expect(FilePreview.load(path: tmp) == .tooLarge(bytes: FilePreview.maxBytes + 1))
}
@Test func inexistenteEsIlegible() { #expect(FilePreview.load(path: "/no/existe/x.txt") == .unreadable) }
@Test func lineaObjetivoSeAcota() {
    #expect(FilePreview.targetLine(900, lineCount: 40) == 40)
    #expect(FilePreview.targetLine(0, lineCount: 40) == 1)
    #expect(FilePreview.targetLine(nil, lineCount: 40) == nil)
    #expect(FilePreview.targetLine(3, lineCount: 0) == nil)
}
@Test func rutaVisible() {
    #expect(FilePreview.displayPath("/p/repo/Sources/A.swift", base: "/p/repo") == "Sources/A.swift")
    #expect(FilePreview.displayPath("/p/repo", base: "/p/repo") == ".")
    #expect(FilePreview.displayPath("/p/repository/x", base: "/p/repo") == "/p/repository/x")
    #expect(FilePreview.displayPath(NSHomeDirectory() + "/x", base: nil) == "~/x")
}
@Test func ordenCarpetasPrimeroSinMayusculas() {
    let e = { (n: String, d: Bool) in DirectoryEntry(name: n, path: "/r/" + n, isDirectory: d) }
    #expect(DirectoryListing.sorted([e("b.txt", false), e("Zeta", true), e(".env", false), e("alfa", true), e("A.md", false)]).map(\.name)
            == ["alfa", "Zeta", ".env", "A.md", "b.txt"])
}
@Test func carpetaIlegibleLanza() { #expect(throws: (any Error).self) { try DirectoryListing.entries(atPath: "/no/existe") } }
```

- [ ] **Step 2: Run to verify they fail**

Run: `swift test --package-path Packages/TallerCore --filter FilePreviewTests`
Expected: FAIL (no compila: `FilePreview` no existe).

- [ ] **Step 3: Implement `FilePreview.swift`** con las firmas de arriba. Comentarios de documentación en español, como el resto de `TallerCore`.

- [ ] **Step 4: Run to verify they pass**

Run: `swift test --package-path Packages/TallerCore --filter FilePreviewTests`
Expected: PASS. Después `swift test --package-path Packages/TallerCore` entero, en verde.

- [ ] **Step 5: Commit**

```bash
git add Packages/TallerCore/Sources/TallerCore/FilePreview.swift Packages/TallerCore/Tests/TallerCoreTests/FilePreviewTests.swift
git commit -m "feat: lectura de ficheros y carpetas para el visor"
```

### Task 2: Historial de navegación del visor en TallerCore

**Files:**
- Create: `Packages/TallerCore/Sources/TallerCore/FileBrowserHistory.swift`
- Test: `Packages/TallerCore/Tests/TallerCoreTests/FileBrowserHistoryTests.swift`

**Interfaces:**
- Produces:
  - `public enum FileLocation: Equatable, Sendable { case file(path: String, line: Int?); case directory(path: String) }` con `public var path: String`.
  - `public struct FileBrowserHistory: Equatable, Sendable` con `public private(set) var current: FileLocation?`, `public var canGoBack: Bool`, `public var canGoUp: Bool` (hay `current` y su ruta no es `/`).
  - `public mutating func go(to: FileLocation)` — apila `current` (si hay y es distinta) y pasa a la nueva.
  - `public mutating func goBack()` — desapila; sin historial no hace nada.
  - `public mutating func goUp()` — `go(to: .directory(padre))`; el padre de un fichero es su carpeta; el de una carpeta, la de arriba.
  - `public mutating func reset(to: FileLocation)` — vacía el historial y pone `current` (lo usa un ⌘clic nuevo desde la terminal).

- [ ] **Step 1: Write the failing tests** (`@Suite struct FileBrowserHistoryTests`)

```swift
@Test func irYVolver() {
    var h = FileBrowserHistory(); h.reset(to: .directory(path: "/r"))
    h.go(to: .file(path: "/r/a.txt", line: nil)); h.goBack()
    #expect(h.current == .directory(path: "/r")); #expect(!h.canGoBack)
}
@Test func subirDesdeFicheroVaASuCarpetaYAtrasVuelveAlFichero() {
    var h = FileBrowserHistory(); h.reset(to: .file(path: "/r/s/a.swift", line: 4))
    h.goUp(); #expect(h.current == .directory(path: "/r/s"))
    h.goUp(); #expect(h.current == .directory(path: "/r"))
    h.goBack(); h.goBack()
    #expect(h.current == .file(path: "/r/s/a.swift", line: 4)); #expect(!h.canGoBack)
}
@Test func irAlMismoSitioNoApila() {
    var h = FileBrowserHistory(); h.reset(to: .directory(path: "/r"))
    h.go(to: .directory(path: "/r")); #expect(!h.canGoBack)
}
@Test func raizNoSube() {
    var h = FileBrowserHistory(); h.reset(to: .directory(path: "/"))
    #expect(!h.canGoUp); h.goUp(); #expect(h.current == .directory(path: "/"))
}
@Test func resetBorraElHistorial() {
    var h = FileBrowserHistory(); h.reset(to: .directory(path: "/r")); h.go(to: .directory(path: "/r/s"))
    h.reset(to: .directory(path: "/x")); #expect(!h.canGoBack)
}
```

- [ ] **Step 2: Run to verify they fail** — `swift test --package-path Packages/TallerCore --filter FileBrowserHistoryTests` → FAIL (no compila).
- [ ] **Step 3: Implement `FileBrowserHistory.swift`** con las firmas de arriba (padre con `NSString.deletingLastPathComponent`).
- [ ] **Step 4: Run to verify they pass** — mismo comando → PASS; suite entera en verde.
- [ ] **Step 5: Commit**

```bash
git add Packages/TallerCore/Sources/TallerCore/FileBrowserHistory.swift Packages/TallerCore/Tests/TallerCoreTests/FileBrowserHistoryTests.swift
git commit -m "feat: historial de navegación del visor de ficheros"
```

### Task 3: Hueco derecho con dos ocupantes y modelo del visor

**Files:**
- Create: `Taller/Model/FileViewerModel.swift`
- Modify: `Taller/UI/WindowState.swift`, `Taller/UI/AppActions.swift`, `Taller/UI/RootView.swift`, `Taller/TallerApp.swift:124`

**Interfaces:**
- Consumes: `FilePreview`, `DirectoryListing`, `FileBrowserHistory`, `FileLocation` (Tasks 1–2).
- Produces:
  - En `WindowState`: `enum RightPanel: Equatable { case none, changes, file }`, `var rightPanel: RightPanel = .none` que **sustituye** a `changesOpen`; `var changesOpen: Bool { rightPanel == .changes }` solo lectura para no tocar a quien lo lee; `@ObservationIgnored let fileViewer = FileViewerModel()`.
  - `@Observable @MainActor final class FileViewerModel` con:
    - `private(set) var history = FileBrowserHistory()`
    - `enum State: Equatable { case loading, text(lines: [String], target: Int?), directory([DirectoryEntry]), binary, tooLarge(bytes: Int), unreadable }`, `private(set) var state: State = .loading`
    - `var baseDirectory: String?` (carpeta de la sesión, para `FilePreview.displayPath`)
    - `func open(_ location: FileLocation)` → `history.reset(to:)` + cargar; `func navigate(to: FileLocation)`, `func goBack()`, `func goUp()`, `func reload()`.
    - Carga en `Task.detached` con un token que descarta resultados viejos (mismo patrón que `diffToken` en `ChangesModel`). Carpeta → `DirectoryListing.entries` (si lanza, `.unreadable`). Fichero → `FilePreview.load`; `.text(lines)` → `.text(lines:, target: FilePreview.targetLine(line, lineCount:))`.
  - En `AppActions`: `setChangesOpen(_:)` y `toggleChanges()` pasan a escribir `rightPanel` (abrir → `.changes`, sustituyendo al visor; cerrar → `.none` solo si estaba en `.changes`); con el visor abierto, ⌘⇧D abre cambios; nuevo `func showFile(_ file: TerminalLink.Resolved)` — muestra la ventana si está oculta, cierra Estadísticas, `fileViewer.baseDirectory = focused?.record.path`, `fileViewer.open(...)` (`.directory` si la ruta es carpeta según `fileExists(atPath:isDirectory:)`, si no `.file(path:line:)`) y `animatePanels { rightPanel = .file }`; nuevo `func closeRightPanel()`. `showStats()` pone `rightPanel = .none`.
  - Menú (`TallerApp.swift:124`): mismo texto, sigue leyendo `changesOpen`.

- [ ] **Step 1: Implementar** `WindowState.rightPanel`, `FileViewerModel` y los cambios de `AppActions` con las firmas de arriba. En `RootView`, `panelSession`/`changesTrigger` siguen dependiendo de `changesOpen`; el visor aún no se pinta.
- [ ] **Step 2: Compilar**

Run: `xcodegen generate && set -o pipefail; xcodebuild -project Taller.xcodeproj -scheme Taller build 2>&1 | tail -5`
Expected: `** BUILD SUCCEEDED **`.

- [ ] **Step 3: Comprobar a mano** que ⌘⇧D, el botón de cambios de la barra superior y el menú *Mostrar/Ocultar cambios* siguen abriendo y cerrando el panel de cambios igual que antes.
- [ ] **Step 4: Commit**

```bash
git add Taller/Model/FileViewerModel.swift Taller/UI/WindowState.swift Taller/UI/AppActions.swift Taller/UI/RootView.swift Taller/TallerApp.swift
git commit -m "refactor: el panel derecho admite cambios o visor de ficheros"
```

### Task 4: Panel "Fichero" y ⌘clic desde la terminal

**Files:**
- Create: `Taller/UI/FileViewerPanel.swift`
- Modify: `Taller/UI/RootView.swift`, `Taller/Terminal/TerminalSession.swift:482`, `Taller/Terminal/TerminalFileOpener.swift`

**Interfaces:**
- Consumes: `FileViewerModel`, `AppActions.showFile(_:)`, `AppActions.closeRightPanel()`, `WindowState.rightPanel` (Task 3); `FilePreview.displayPath` (Task 1).
- Produces:
  - `extension Notification.Name { static let tallerShowFile = Notification.Name("TallerShowFile") }` en `TerminalFileOpener.swift`; `object` = `TerminalLink.Resolved` envuelto en una caja `final class` si hace falta por `Sendable`.
  - `TerminalFileOpener.show(_ file: TerminalLink.Resolved)` publica la notificación.
  - `struct FileViewerPanel: View { let viewer: FileViewerModel; let onClose: () -> Void }`, `.frame(width: ChangesPanel.width)`.

- [ ] **Step 1: Terminal.** En `requestOpenLink` (`TerminalSession.swift:482`), tras resolver `file`: si `NSApp.currentEvent?.modifierFlags.contains(.option) == true` → `TerminalFileOpener.open(file)` (lo de hoy); si no → `TerminalFileOpener.show(file)`. Vale para la terminal de Claude Code y para la shell auxiliar (misma clase).
- [ ] **Step 2: RootView.** `.onReceive(NotificationCenter.default.publisher(for: .tallerShowFile))` → `actions.showFile`. Generalizar `changesPanel(_:)` a un `rightPanel` que pinta `ChangesPanel` con `.changes` (como ahora, necesita sesión con foco) o `FileViewerPanel` con `.file` (no necesita sesión), con el mismo cálculo `beside`, sombras, transición y ancho para `SplitDropOverlay`.
- [ ] **Step 3: FileViewerPanel.** Cabecera de `Theme.toolbarHeight` como la de `ChangesPanel`: botones *Atrás* (`chevron.left`, desactivado sin historial), *Subir* (`arrow.up`, desactivado si `!canGoUp`), título = `FilePreview.displayPath(history.current.path, base: baseDirectory)` con `truncationMode(.head)`, y botones *Abrir en editor* (`square.and.pencil`, `TerminalFileOpener.open`), *Mostrar en Finder* (`folder`, `activateFileViewerSelecting`), *Actualizar* (`arrow.clockwise`), *Cerrar* (`xmark`). Cuerpo según `state`:
  - `.loading` → "Leyendo…"; `.binary` → "Fichero binario"; `.tooLarge` → "Fichero demasiado grande (N MB)"; `.unreadable` → "No se puede leer". Los tres últimos con botones *Abrir en editor* y *Mostrar en Finder*.
  - `.text` → `ScrollViewReader` + `ScrollView([.vertical, .horizontal])` + `LazyVStack` de filas: número de línea (`Theme.mono(11)`, `Theme.mutedText`, alineado a la derecha) y texto (`Theme.mono(12)`, `textSelection(.enabled)`). La fila `target` con fondo `Theme.selectedRow` y `scrollTo(target, anchor: .center)` al aparecer y al cambiar.
  - `.directory` → lista de filas de 26 pt (icono `folder`/`doc`, nombre); clic en carpeta → `navigate(.directory)`, en fichero → `navigate(.file(path:, line: nil))`. Carpeta vacía → "Carpeta vacía".
- [ ] **Step 4: Compilar** — mismo comando que Task 3 → `** BUILD SUCCEEDED **`.
- [ ] **Step 5: Comprobar a mano** (anotar resultado en el PR):
  1. ⌘clic en `Sources/X.swift:42` dicho por Claude → panel con el fichero, línea 42 resaltada y centrada.
  2. ⌘clic en una carpeta → listado; entrar, abrir un fichero, *Atrás*, *Subir*.
  3. ⌘⌥clic en la misma ruta → editor externo (o Finder para una carpeta), como antes.
  4. Con el visor abierto, ⌘⇧D → cambios; ⌘⇧D otra vez → se cierra.
  5. Un `.png` o binario → aviso con los dos botones; un fichero de más de 2 MB → aviso de tamaño.
  6. Ventana estrecha → el panel se superpone con sombra, como el de cambios.
  7. ⌘clic en una URL `https://…` → navegador, sin cambios.
- [ ] **Step 6: Commit**

```bash
git add Taller/UI/FileViewerPanel.swift Taller/UI/RootView.swift Taller/Terminal/TerminalSession.swift Taller/Terminal/TerminalFileOpener.swift
git commit -m "feat: visor de ficheros a la derecha de la terminal con ⌘clic"
```

### Task 5: README y atajos

**Files:**
- Modify: `README.md` (sección de atajos/funciones), `Taller/UI/ShortcutsSheet.swift`

- [ ] **Step 1:** Añadir ⌘clic (ver en el panel) y ⌘⌥clic (abrir en el editor) en la hoja de atajos y en el README, con el mismo formato que las entradas vecinas.
- [ ] **Step 2:** Compilar como en Task 3 → `** BUILD SUCCEEDED **`.
- [ ] **Step 3: Commit** — `git commit -m "docs: ⌘clic abre el visor de ficheros" -- README.md Taller/UI/ShortcutsSheet.swift`
