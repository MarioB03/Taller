# Arrastrar sesiones: reordenar mejor y soltar para dividir — diseño corto

Fecha: 2026-12-09 · Rama: `feat/barra-lateral` (sigue al diseño de la barra lateral) · Pedido por el
usuario; la forma concreta es propuesta mía, aprobada ("que divida").

## Por qué

Al reordenar en la barra solo se enmarca la fila de destino: no se sabe si la sesión quedará antes o
después, ni que una madre arrastra su grupo. Y para poner una sesión en pantalla dividida hay que
pasar por ⌘D o el menú: arrastrarla al centro es el gesto natural.

## Qué

### 1. Reordenar con línea de inserción

- En vez del borde en la fila de destino, una **línea de inserción** (2 pt, `Theme.accent`, con un
  punto de 6 pt al inicio, como en Finder) en el hueco donde caerá: encima de la fila destino si la
  sesión sube, debajo si baja (la misma regla que ya aplica `SidebarLayout.reorder`). Si se arrastra
  una madre (o una suelta) sobre un grupo, la línea va en el límite del grupo, no entre sus filas.
- La fila arrastrada (y las hijas visibles, si es una madre) se queda **atenuada** (opacidad 0,4)
  mientras dura el arrastre.
- Destino no válido (otro bloque, una hija fuera de su grupo, la misma fila): **sin línea**.
- Al soltar, el cambio de orden se anima (0,2 s).

La posición de la línea sale de lógica pura nueva en `SidebarLayout`:
`insertionMarker(moving:onto:rows:) -> InsertionMarker?` con `InsertionMarker { anchor: UUID,
edge: .top | .bottom }` (la fila junto a la que se pinta y en qué borde), coherente con `reorder`:
`nil` exactamente cuando `reorder` devuelve `nil`.

### 2. Soltar en el centro para dividir

- Mientras se arrastra una sesión de la barra, sobre la zona de terminales aparece una **capa de
  destino** con dos mitades, *Izquierda* y *Derecha*: la mitad bajo el cursor se resalta
  (`Theme.accent` al 15 % de relleno, sin borde) con el avatar y el nombre de la sesión y el texto
  "Soltar a la izquierda" / "Soltar a la derecha"; la otra mitad se queda tenue.
- La capa solo existe durante el arrastre de una sesión (se enciende con el mismo `dragging` que la
  barra, subido a `WindowState.draggingSession`). Así no interfiere con arrastrar ficheros e imágenes
  a la terminal, que siguen yendo a la terminal como hoy.
- Soltar en una mitad:
  - **Sin pantalla dividida:** se divide; la sesión soltada ocupa esa mitad y la que estaba a la
    vista pasa a la otra. Si la soltada es la que ya estaba a la vista, ocupa esa mitad y la otra la
    elige `SessionLayout.secondary` (la primera en espera o la siguiente).
  - **Con pantalla dividida:** la soltada sustituye a la de esa mitad. Si ya estaba en la otra
    mitad, las dos se intercambian. Si ya estaba en esa mitad, no cambia nada.
  - El foco del teclado va a la mitad donde se soltó.
  - Con una sola sesión abierta no aparece la capa (no hay con qué dividir).
- Lógica pura nueva en `SessionLayout`:
  `splitDrop(dragged: UUID, side: PaneSide, selected: UUID?, secondary: UUID?, isSplit: Bool,
  order: [UUID], waiting: Set<UUID>) -> (primary: UUID, secondary: UUID)?` con
  `PaneSide { left, right }`; `nil` si no hay con qué dividir. `order` es el orden numerado de la
  barra (las hijas ocultas no se eligen nunca).

## No objetivos

- Arrastrar desde el grupo *Necesitan tu atención* para reordenar (sigue sin reordenarse; sí se
  puede arrastrar desde ahí al centro para dividir).
- Más de dos paneles.
- Arrastrar paneles entre sí desde las terminales.

## Pruebas

- `SidebarLayoutTests`: `insertionMarker` arriba/abajo, en el límite de un grupo al mover una madre,
  `nil` en los mismos casos que `reorder`.
- `SessionLayoutTests`: `splitDrop` sin dividir (otra sesión, la misma que está a la vista), con
  dividir (sustituir, intercambiar, misma mitad), una sola sesión → `nil`, nunca la misma en los dos.
- A mano (checklist): la línea en sitio correcto subiendo y bajando, grupo atenuado, sin línea en
  destino inválido; capa de dividir con las dos mitades, soltar en cada caso, ficheros e imágenes
  siguen pegándose en la terminal fuera del arrastre de sesiones.
