# Pantalla dividida que se cierra y redimensiona, y anidar solo lo que tiene padre — diseño corto

Fecha: 2026-12-09 · Rama: `fix/dividido-y-anidado` (desde `develop`) · Lo encontró el usuario
probando la v1.9; la forma concreta la propuse yo y la aprobó ("Sí, esa regla").

## Por qué

- Con la pantalla dividida no se puede quitar un panel ni cambiar su ancho: cada uno ocupa siempre
  la mitad (`PaneArea.Layout`).
- Abrir otra sesión del mismo proyecto la anida bajo la primera aunque no venga de ella. El usuario
  espera que solo se aniden las que tienen un padre.

## 1. Pantalla dividida

- **Cerrar un panel**: × en la cabecera de cada panel (`PaneHeader`), visible al pasar el ratón
  (como en el resto de la app), con ayuda "Quitar de la pantalla dividida". Quita ese panel y el
  otro pasa a pantalla completa (seleccionado y con el foco). La sesión no se cierra.
- **Redimensionar**: la línea de 1 pt entre paneles se arrastra (zona de agarre de 6 pt, cursor de
  redimensionar en horizontal). Mínimo 320 pt por panel; si no caben, 50/50. La fracción (0…1) se
  guarda en `UserDefaults` ("splitFraction") y se recuerda. Doble clic en la línea → 0,5.
  Mientras se arrastra, las terminales no se redimensionan (mismo congelado que con la barra
  lateral, `settledSize`): se redimensionan una vez al soltar.

## 2. Anidar solo lo que tiene padre

Regla nueva (sustituye a "mismo repo se anida bajo la primera"):

- **Padre explícito**: una sesión creada *desde* otra guarda `SessionRecord.parentID`: worktree
  creado desde una sesión, conversación retomada desde una sesión, y "Abrir terminal aquí" cuando
  exista. Se anida bajo ese padre.
- **Worktree**: una sesión cuya carpeta es un worktree enlazado (git-dir ≠ git-common-dir) y que no
  tiene padre explícito se anida bajo la primera sesión (en orden de la barra, mismo bloque) de la
  carpeta principal del mismo repo (misma clave de repo y no es worktree enlazado), si la hay.
- **Lo demás no se anida**: abrir otra vez la misma carpeta desde la paleta crea una sesión suelta.
- Un solo nivel: si el padre es a su vez hija, se anida bajo la raíz.
- Padre en otro bloque (una fijada y la otra no) o ya cerrado → la sesión queda suelta (si es un worktree enlazado, vuelve a la regla de worktree). Al cerrar el
  padre no se reescribe nada: sus hijas se ven sueltas (el `parentID` apunta a una sesión que ya no
  existe y se ignora).
- Las sesiones ya guardadas no tienen `parentID`: se ven sueltas, salvo los worktrees.
- El grupo plegado pasa a identificarse por el id de la cabeza (los plegados guardados por clave de
  repo se ignoran).
- Todo lo demás de la barra no cambia: reordenar dentro del grupo, la madre arrastra el grupo,
  madre en espera, cabeza provisional, ⌘1…⌘9.

`sessions.json`: `parentID` con `decodeIfPresent`, no se escribe si es `nil`.

## No objetivos

- Más de dos paneles; dividir en vertical.
- Cambiar el padre de una sesión arrastrándola (reordenar no cambia parentescos).

## Pruebas

- `SidebarLayoutTests`: misma carpeta sin padre → suelta; padre explícito → hija; worktree sin padre
  → bajo la principal; worktree sin principal abierta → suelto; padre en otro bloque → suelta; padre
  cerrado → suelta; cadena → bajo la raíz; los tests de reordenar, plegar, madre en espera y
  numerado se adaptan a la regla nueva.
- `GitInspectorTests`: un worktree real se detecta como enlazado y el repo principal no.
- `SessionRecordTests`: `parentID` ausente en JSON antiguo; nil no se escribe.
- `SessionLayoutTests` (o donde vaya): fracción con mínimos y límites.
- A mano: × en cada panel, redimensionar y doble clic, ancho recordado, sin redimensionar la
  terminal a mitad de arrastre; anidado con la regla nueva.
