# Aviso de choques entre sesiones del mismo repo

## Por qué

Taller anima a abrir varias sesiones en el mismo repo (`ACME2`, `ACME2 · 2`). Si dos de ellas
editan el mismo fichero, hoy nadie lo dice: se descubre al revisar el diff, con los cambios ya
mezclados. El aviso dice en el momento que otra sesión ha tocado ese fichero, para separar el
trabajo (otro worktree) o coordinarlo antes de perder nada.

## Objetivos

- Marcar en la fila de las dos sesiones que han editado el mismo fichero, con cuál y qué fichero.
- Un aviso del sistema la primera vez por fichero.
- Desde la marca, ir a la otra sesión o abrir un worktree.

## No objetivos

- Detectar cambios hechos fuera de las herramientas de edición de Claude Code: `Bash` (`sed -i`,
  `git checkout`…), la shell auxiliar o un editor externo.
- Frenar o pedir permiso antes de editar (descartado, ver Enfoques).
- Resolver o fusionar nada.

## Anti-objetivos

- Que el aviso atasque o retrase a Claude Code.
- Avisos repetidos por el mismo fichero o falsos choques entre worktrees distintos.
- Red, ajustes nuevos o escribir en `~/.claude`.

## Enfoques

1. **Solo aviso (elegido).** La edición ocurre; Taller marca las filas y avisa. Reutiliza el
   canal de hooks que ya existe (de un solo sentido) y no puede bloquear a Claude Code.
2. **Avisar y frenar.** `PreToolUse` devuelve `ask` con el motivo y la fila sale con
   *Permitir/Denegar*. Nunca se pisa nada, pero `taller-hook` tendría que esperar la respuesta de
   la app (con caída a permitir si no llega) e interrumpe aunque el choque no importe. Descartado
   por el usuario.

## Diseño

- **Qué se registra.** En `PreToolUse` de `Edit`, `MultiEdit`, `Write` y `NotebookEdit`, la ruta
  absoluta del `tool_input` (`file_path`, o `notebook_path`). Hoy `HookEvent` solo saca el nombre
  para la actividad; hay que exponer la ruta completa.
- **De quién es un fichero.** Una sesión "tiene" un fichero desde que Claude lo edita hasta que:
  git lo ha visto cambiado y luego deja de verlo (commit o descartado), la conversación cambia
  (`/clear`, otra con `--resume`, `SessionStart` de proceso nuevo) o se cierra la sesión. Un
  fichero nuevo sin seguimiento no sale en `git diff HEAD`: se queda tenido hasta que cambia la
  conversación o se cierra la sesión.
- **Mismo fichero.** Se compara la ruta absoluta normalizada (enlaces resueltos). Así dos
  worktrees del mismo repo nunca chocan (rutas distintas), una sesión abierta en una subcarpeta
  del repo choca con la de la raíz, y vale también fuera de un repo git.
- **Choque.** Una sesión edita un fichero que otra sesión tiene. Ambas quedan marcadas con ese
  fichero y la otra sesión.
- **Qué se ve.** Marca discreta en naranja en la fila de cada sesión implicada; ayuda: "`AppModel.swift`
  también lo editó ACME2 · 2" (varios ficheros: el primero y "y N más"). Menú de la marca:
  *Ir a ACME2 · 2* y *Abrir en un worktree…* (la hoja de worktree que ya existe).
- **Aviso del sistema.** Solo la primera vez por (fichero, par de sesiones), con el mismo texto.
- **Cuándo se quita.** Al dejar de tener el fichero cualquiera de las dos sesiones (reglas de
  arriba) o al cerrarse una.

## Restricciones

- El trabajo de decidir choques va en `TallerCore` y con tests; la app solo lo pinta.
- No añade procesos de git: aprovecha los `refreshGit` que ya se lanzan tras herramientas y `Stop`.
- Estilo de UI del proyecto: pocos colores, sin cajas con borde.

## Para quien lo construya

- Dónde guardar el estado (en `SessionModel` o un registro aparte en `AppModel`).
- Cómo cuadrar las rutas (symlinks, `/private/var`…): normalizar con la ruta estándar.
- Cómo sacar los ficheros cambiados del `refreshGit` actual si aún no los guarda.
- Texto exacto de la ayuda, el aviso y el menú, siguiendo el tono del resto de la app.
