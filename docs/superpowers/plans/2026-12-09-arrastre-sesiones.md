# Arrastrar sesiones — plan de implementación

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** línea de inserción y fila atenuada al reordenar en la barra lateral, y soltar una sesión en la zona de terminales para ponerla a la izquierda o a la derecha de la pantalla dividida.

**Architecture:** dónde va la línea (`SidebarLayout.insertionMarker`) y qué sesión queda en cada panel (`SessionLayout.splitDrop`) son lógica pura en `TallerCore` con tests. El estado del arrastre sube de `SidebarView` a `WindowState.draggingSession` para que `PaneArea` pinte la capa de destino solo mientras se arrastra una sesión. `AppModel.applySplit` aplica el resultado.

**Tech Stack:** Swift 6, SwiftUI (macOS 14), Swift Testing, XcodeGen.

**Spec:** `docs/superpowers/specs/2026-12-09-arrastre-sesiones-design.md` (léelo entero). Se apoya en `docs/superpowers/specs/2026-12-09-barra-lateral-design.md` (orden de la barra, anidado).

## Global Constraints

- Rama `feat/barra-lateral`. Un commit por tarea, mensajes `feat:`/`fix:`/`docs:` en español. Nunca el trailer `Co-Authored-By`.
- Lógica pura en `Packages/TallerCore` con tests: `swift test --package-path Packages/TallerCore`.
- Compilar: `xcodegen generate >/dev/null && xcodebuild -project Taller.xcodeproj -scheme Taller -configuration Debug build -quiet`; sin errores y sin warnings nuevos (los únicos admitidos: `TerminalLink.swift:144`, `TerminalSession.swift:432`). En zsh no hay `PIPESTATUS`: mirar el código de salida sin tubería.
- Línea de inserción: 2 pt, `Theme.accent`, punto de 6 pt al inicio. Fila arrastrada y sus hijas visibles: opacidad 0,4. Animación al soltar: 0,2 s.
- Capa de dividir: mitad bajo el cursor con `Theme.accent` al 15 % de relleno, sin borde; textos "Soltar a la izquierda" / "Soltar a la derecha"; avatar y nombre de la sesión.
- Arrastrar ficheros o imágenes a la terminal no cambia: la capa solo existe mientras se arrastra una sesión de la barra.
- Textos de la UI en español; sin red; sin colores fuera de `Theme`.

## Review Focus

1. **Soltar en el centro la sesión que ya está a la vista sin dividir**: se divide y la otra mitad la elige `SessionLayout.secondary`; nunca la misma sesión en los dos paneles (test en Tarea 1).
2. **Soltar en la otra mitad una sesión que ya está en pantalla dividida**: se intercambian (test en Tarea 1).
3. **Arrastrar ficheros/imágenes a la terminal tras haber arrastrado sesiones**: siguen llegando a la terminal; `draggingSession` vuelve a `nil` al soltar, al cancelar y si el arrastre acaba fuera de la ventana (Tarea 3, comprobación a mano en Tarea 4).
4. **Línea de inserción y movimiento real coinciden**: `insertionMarker` es `nil` exactamente cuando `reorder` es `nil`, y su borde corresponde al sitio donde `reorder` deja la sesión (test en Tarea 1).
5. **Una sola sesión abierta**: no aparece la capa de dividir (Tarea 3).

---

### Task 1: Lógica pura — línea de inserción y soltar para dividir

**Files:**
- Modify: `Packages/TallerCore/Sources/TallerCore/SidebarLayout.swift`, `Packages/TallerCore/Sources/TallerCore/SessionLayout.swift`
- Test: `SidebarLayoutTests.swift`, `SessionLayoutTests.swift`

**Interfaces:**
- Consumes: `SidebarRow`, `SidebarLayout.reorder(moving:onto:rows:)`, `SessionLayout.secondary(order:selected:waiting:)` (existentes).
- Produces:

```swift
public struct InsertionMarker: Equatable, Sendable {
    public enum Edge: Equatable, Sendable { case top, bottom }
    public let anchor: UUID   // fila junto a la que se pinta la línea
    public let edge: Edge
}
extension SidebarLayout {
    /// Dónde pintar la línea al soltar `moving` sobre `target`. `nil` exactamente cuando
    /// `reorder(moving:onto:rows:)` es `nil`. Sube → borde superior de la primera fila del destino
    /// efectivo (el grupo de `target` si se mueve un grupo); baja → borde inferior de su última fila visible.
    public static func insertionMarker(moving: UUID, onto target: UUID, rows: [SidebarRow]) -> InsertionMarker?
}
public enum PaneSide: Equatable, Sendable { case left, right }
extension SessionLayout {
    /// Paneles tras soltar `dragged` en `side` (spec §2). `order`: orden numerado de la barra.
    /// `nil` si no hay otra sesión con la que dividir.
    public static func splitDrop(dragged: UUID, side: PaneSide, selected: UUID?, secondary: UUID?,
                                 isSplit: Bool, order: [UUID], waiting: Set<UUID>) -> (primary: UUID, secondary: UUID)?
}
```

- [ ] **Step 1: Tests que fallan** (ids `a…e`):
  - `lineaArribaAlSubir` / `lineaAbajoAlBajar`: en `[a, b, c]` sueltas, `insertionMarker(moving: c, onto: a)` → `(a, .top)`; `(moving: a, onto: c)` → `(c, .bottom)`.
  - `lineaEnElLimiteDelGrupoAlMoverUnaMadre`: `[a r1, c r1, b r2]`, `insertionMarker(moving: b, onto: c)` → `(a, .top)`; `[b r2, a r1, c r1]`, `(moving: b, onto: a)` → `(c, .bottom)`; con el grupo plegado, `(c es oculta)` → `(a, .bottom)`.
  - `sinLineaDondeNoSeMueve`: para cada caso `nil` de los tests de `reorder` existentes (hija fuera del grupo, otro bloque, misma fila), `insertionMarker` también es `nil`.
  - `dividirSinPantallaDivididaConOtraSesion`: selected `a`, no split, `splitDrop(dragged: b, side: .right, …)` → `(a, b)`; `side: .left` → `(b, a)`.
  - `dividirConLaQueYaSeVe`: selected `a`, no split, order `[a, b, c]`, waiting `[c]`, `splitDrop(dragged: a, side: .left, …)` → `(a, c)`; `side: .right` → `(c, a)`.
  - `sustituirConPantallaDividida`: `(a | b)`, `splitDrop(dragged: c, side: .right)` → `(a, c)`; `side: .left` → `(c, b)`.
  - `intercambiarSiYaEstaEnLaOtraMitad`: `(a | b)`, `splitDrop(dragged: b, side: .left)` → `(b, a)`.
  - `mismaMitadNoCambia`: `(a | b)`, `splitDrop(dragged: a, side: .left)` → `(a, b)`.
  - `unaSolaSesionNoDivide`: order `[a]` → `nil`.
- [ ] **Step 2:** `swift test --package-path Packages/TallerCore --filter "SidebarLayoutTests|SessionLayoutTests"` → FAIL.
- [ ] **Step 3:** implementar. `insertionMarker` reutiliza la misma resolución de destino que `reorder` (extrae un helper privado compartido para no duplicarla).
- [ ] **Step 4:** suite completa → PASS.
- [ ] **Step 5:** commit `feat: posición de la línea de inserción y paneles al soltar una sesión para dividir`.

### Task 2: Reordenar con línea de inserción y fila atenuada

**Files:**
- Modify: `Taller/UI/WindowState.swift`, `Taller/UI/SidebarView.swift`, `Taller/UI/SessionRow.swift`

**Interfaces:**
- Consumes: `SidebarLayout.insertionMarker` (Tarea 1), `model.sidebarRows`, `model.move(_:onto:)`.
- Produces: `WindowState.draggingSession: UUID?` (sustituye al `@State dragging` de `SidebarView`; la `Task` que lo limpia al soltar el botón se mantiene, ahora sobre `window.draggingSession`). Tarea 3 lo lee.

- [ ] **Step 1:** `SidebarView` mueve `dragging` a `window.draggingSession` (pásale `window` desde `RootView` si no lo tiene). Al pasar por encima de una fila calcula `insertionMarker(moving: draggingSession, onto: fila, rows: model.sidebarRows)`; guarda el marcador en `@State` en vez de `dropTarget`.
- [ ] **Step 2:** `SessionRow` sustituye `isDropTarget` por `insertion: InsertionMarker.Edge?`: pinta la línea (2 pt, `Theme.accent`, punto de 6 pt a la izquierda) en un `overlay(alignment: .top/.bottom)` sin cambiar la altura de la fila. Recibe `isDragged: Bool` → `opacity(0.4)`; es `true` para la fila arrastrada y, si es una madre, para sus hijas visibles.
- [ ] **Step 3:** el drop sigue llamando a `model.move`, dentro de `withAnimation(.easeInOut(duration: 0.2))`; limpia marcador y `draggingSession`.
- [ ] **Step 4:** compilar → éxito sin warnings nuevos.
- [ ] **Step 5:** commit `feat: línea de inserción y fila atenuada al reordenar sesiones`.

### Task 3: Soltar en la zona de terminales para dividir

**Files:**
- Create: `Taller/UI/SplitDropOverlay.swift`
- Modify: `Taller/UI/PaneView.swift` (`PaneArea`), `Taller/Model/AppModel.swift`, `Taller/UI/AppActions.swift`, `Taller/UI/SidebarView.swift` (las filas de *Necesitan tu atención* también se pueden arrastrar, solo hacia el centro)

**Interfaces:**
- Consumes: `SessionLayout.splitDrop`, `PaneSide` (Tarea 1); `WindowState.draggingSession` (Tarea 2).
- Produces:
  - `AppModel.applySplit(primary: UUID, secondary: UUID)` — pone `selectedID`, `secondaryID`, `isSplit = true` (y `registry.isSplit`), `launchVisible()`, `refreshGit` de las dos, `save()`.
  - `AppActions.dropForSplit(_ id: UUID, side: PaneSide)` — llama a `splitDrop` con el orden numerado de la barra y la espera actual; si da resultado, `model.applySplit`, `window.focusedPane = side == .left ? .primary : .secondary`, `window.statsOpen = false`; limpia `window.draggingSession`.

- [ ] **Step 1:** `SplitDropOverlay(session:actions:)`: dos mitades a todo el alto; `dropDestination(for: SessionRowDrag.self)` en cada una con `isTargeted` para resaltar (relleno `Theme.accent.opacity(0.15)`, sin borde), avatar + nombre + "Soltar a la izquierda"/"Soltar a la derecha"; la otra mitad, tenue.
- [ ] **Step 2:** `PaneArea` la pinta encima de las terminales solo si `window.draggingSession != nil` y hay ≥ 2 sesiones; mientras está, las terminales no tienen el teclado (como con las paletas).
- [ ] **Step 3:** permitir arrastrar las filas de *Necesitan tu atención* (mismo `draggable`), pero sin `dropDestination` de reordenar en ese grupo.
- [ ] **Step 4:** `draggingSession` vuelve a `nil` al soltar en cualquier sitio, al cancelar y si el arrastre acaba fuera de la ventana (la `Task` de limpieza de Tarea 2 lo cubre; comprueba que también corre tras un drop en la capa).
- [ ] **Step 5:** compilar → éxito sin warnings nuevos; suite de TallerCore → PASS.
- [ ] **Step 6:** commit `feat: soltar una sesión en la zona de terminales para ponerla en pantalla dividida`.

### Task 4: Lista manual

**Files:**
- Modify: `docs/checklist-manual.md`

- [ ] **Step 1:** subsección *Arrastrar sesiones* dentro de *Barra lateral (v1.9)*: la línea en su sitio subiendo y bajando, en el límite del grupo al mover una madre, grupo atenuado, sin línea en destino inválido; capa de dividir con las dos mitades y cada caso del spec §2 (sin dividir con otra / con la que se ve; con dividir sustituir / intercambiar / misma mitad); foco en la mitad soltada; arrastrar desde *Necesitan tu atención* al centro; una sola sesión sin capa; ficheros e imágenes siguen pegándose en la terminal después.
- [ ] **Step 2:** commit `docs: comprobaciones manuales del arrastre de sesiones`.
