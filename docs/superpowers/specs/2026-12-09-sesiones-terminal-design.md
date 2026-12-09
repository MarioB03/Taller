# Sesiones de terminal (sin Claude Code) — diseño corto

Fecha: 2026-12-09 · Rama: `feat/sesiones-terminal` · Pedido por el usuario ("al abrir
una sesión no sea directamente Claude Code, por si queremos una terminal"); la forma concreta la
propuse yo y la aprobó con la condición "sin atajos, de otra forma".

## Por qué

Hoy toda sesión lanza `claude …; exec "$SHELL" -l`. Para tener una terminal sin más en una carpeta
hay que abrir Claude y salir de él. Se quiere poder elegir, de forma visible y fácil.

## Enfoques considerados

- **Atajos en la paleta (⌥↩, ⌥⌘↩)**: descartado por el usuario ("sin atajos").
- **Preguntar siempre qué abrir al crear**: un paso más en cada sesión de Claude, que es lo habitual.
- **Selector visible en la paleta + entradas con nombre en la pantalla vacía, menú contextual y ⌘K**
  (elegido): sin pasos de más para Claude, a un clic para la terminal.

## Qué

1. **Paleta de nueva sesión**: arriba, junto al buscador, un selector segmentado siempre visible
   **Claude Code | Terminal**. Empieza en *Claude Code* cada vez que se abre la paleta (no se
   recuerda). Con *Terminal*, la carpeta elegida se abre como terminal; el texto de la acción de la
   fila cambia ("Abrir con Claude" / "Abrir terminal"). La opción de worktree funciona igual con
   las dos.
2. **Pantalla vacía**: dos botones, *Nueva sesión de Claude…* y *Nueva terminal…*; el segundo abre
   la paleta con *Terminal* marcado.
3. **Menú contextual de una sesión**: "Abrir terminal aquí" → terminal nueva en la misma carpeta o
   worktree, sin paleta.
4. **⌘K**: entrada "Nueva terminal…" (como el botón de la pantalla vacía).
5. **En la barra**: sesión normal (se anida con las de su repo, se fija, colorea, arrastra y va a
   pantalla dividida), con icono `>_` en lugar del avatar del repo (el color de la sesión se aplica
   al icono).
6. **Lo que es solo de Claude no aparece** en una terminal: estado de Claude y grupo *Necesitan tu
   atención*, Conversaciones, Argumentos, estadísticas de Claude, relanzar/reanudar Claude.
7. **Reabrir la app**: una terminal vuelve a abrir `$SHELL -l` en su carpeta; no se intenta restaurar
   nada.
8. **Persistencia**: `SessionRecord.kind: SessionKind` (`claude` | `terminal`), decodificación
   tolerante con valor por defecto `claude` y sin escribirlo cuando es `claude` (como `colorIndex`),
   para que ficheros viejos carguen y una versión anterior de Taller lo ignore.

## No objetivos

- Convertir una sesión existente de Claude a terminal o al revés.
- Elegir qué shell o comando lanzar (siempre `$SHELL -l`).
- Atajos de teclado nuevos.

## Lo que queda al constructor

Dónde vive exactamente el selector en la vista de la paleta, el icono SF Symbol concreto
(`terminal` o similar) y cómo se pasa el `kind` del botón de la pantalla vacía a la paleta.

## Pruebas

- `SessionRecordTests`: `kind` por defecto `claude` en JSON antiguo; `terminal` ida y vuelta; `claude`
  no se escribe.
- Comando de arranque según `kind` (lógica pura en TallerCore): terminal → sin `claude`.
- A mano: selector en la paleta, botones de la pantalla vacía, "Abrir terminal aquí", ⌘K, icono en la
  barra, nada de Claude en una terminal, reabrir la app.
