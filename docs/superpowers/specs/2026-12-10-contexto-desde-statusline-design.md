# Contexto con el porcentaje de Claude Code

## Por qué

Taller calcula el % de contexto con los tokens del transcript divididos entre una ventana: la
de Ajustes (200k o 1M) o un `autoCompactWindow` numérico de `~/.claude/settings.json`. Con
`"autoCompactWindow": "auto"` (Opus 5.5 en el Mac del usuario) Claude Code elige la ventana por
dentro y Taller no puede saberla: con 114k tokens, Taller marca 11 % (sobre 1M) y la statusline
28 %. Lo que importa es lo que falta para que Claude Code compacte, y ese número solo lo tiene
Claude Code: se lo pasa a la statusline como `context_window.used_percentage`.

## Qué se hace

1. **Statusline de Taller.** El fichero que Taller pasa con `claude --settings` incluye ahora
   `statusLine` con la orden `taller-hook StatusLine`. Lleva el `padding` y el
   `refreshInterval` de la statusline del usuario, si tiene (de `~/.claude/settings.json`,
   leído al arrancar Taller).
2. **`taller-hook StatusLine`**: lee el JSON de stdin, lo reenvía a la app por el socket (como
   un hook más, con plazo corto) y después ejecuta con `/bin/sh -c` la statusline del usuario
   con el mismo JSON en stdin; su salida y su código de salida pasan tal cual. La del usuario se
   busca como la buscaría Claude Code sin Taller: `<proyecto>/.claude/settings.local.json`,
   `<proyecto>/.claude/settings.json` y `~/.claude/settings.json`, la primera que tenga
   `statusLine.command` (`<proyecto>` = `workspace.project_dir` del JSON, o la carpeta actual).
   Si no hay, o si es la propia `taller-hook` (bucle), no imprime nada.
3. **En la app**: evento nuevo `.statusLine(usedPercentage:)`. No cambia el estado de la sesión.
   Guarda el porcentaje en la sesión; se borra al cambiar de conversación (otro transcript).
4. **El medidor** (`ContextGauge`) usa ese porcentaje si lo hay; si no (Claude Code antiguo,
   aún sin primera respuesta), el cálculo de siempre. La ayuda del chip dice «según Claude Code».

## Límites

- Nunca se escribe en `~/.claude`: solo se lee.
- Solo afecta a sesiones abiertas (o reabiertas) después de instalar la versión.
- Las terminales no llevan `--settings`, así que no cambian.
- Sin statusline propia, el usuario no ve ninguna diferencia: la de Taller no imprime nada.
- Los ajustes gestionados (políticas de empresa) no se miran al buscar la statusline del usuario.

## Alternativas descartadas

- Deducir la ventana de `"auto"`: depende de la versión de Claude Code y no está documentada.
- Pedir al usuario la ventana en Ajustes: es lo que hay hoy y es justo lo que falla.
