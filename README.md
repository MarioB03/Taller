<div align="center">

<img src="Taller/Assets.xcassets/AppIcon.appiconset/icon_256x256@2x.png" width="128" height="128" alt="Icono de Taller">

# Taller

**Todas tus sesiones de Claude Code en una sola ventana nativa de macOS.**

Lanza, vigila y responde a varias conversaciones a la vez, sin perderte cuál te está esperando.

[![Última versión](https://img.shields.io/github/v/release/MarioB03/Taller?label=versi%C3%B3n&color=D97757)](https://github.com/MarioB03/Taller/releases/latest)
![macOS 14+](https://img.shields.io/badge/macOS-14%2B-000000?logo=apple&logoColor=white)
![Swift 6](https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white)
![SwiftUI](https://img.shields.io/badge/SwiftUI-nativa-0A84FF)
![Sin telemetría](https://img.shields.io/badge/telemetr%C3%ADa-cero-34C759)

[Instalar](#instalar) · [Funciones](#funciones) · [Atajos](#atajos) · [Cómo funciona](#cómo-funciona) · [Privacidad](#privacidad-y-red) · [Desarrollo](#desarrollo)

</div>

---

## Por qué Taller

Con tres o cuatro sesiones de Claude Code abiertas en pestañas de terminal, la pregunta de
siempre es *¿cuál me está esperando?* Taller responde a eso y a lo que viene después.

|   |   |
|---|---|
| **Sabes quién te necesita** | Las sesiones que esperan tu respuesta suben a un grupo propio, con desde cuándo esperan. <kbd>⌘</kbd><kbd>⇧</kbd><kbd>A</kbd> te lleva a la siguiente. |
| **Permisos sin cambiar de ventana** | Cuando Claude Code pide permiso, la fila dice qué pide (`Bash · git push`) y trae *Permitir* y *Denegar*. También desde el aviso del sistema. |
| **El contexto, a la vista** | El % de la ventana de contexto de cada conversación, el mismo que da Claude Code, en verde, amarillo, naranja o rojo. Con *Compactar* a un clic. |
| **Tu uso, medido** | Tokens del día en la barra lateral y un panel de estadísticas con heatmap anual, rachas, proyectos, modelos y herramientas. |
| **Git y worktrees integrados** | Rama, cambios sin commitear, commits por subir y bajar, panel de diff y sesiones en worktrees con un atajo. |
| **Nativa y discreta** | SwiftUI, sin Electron. No hace tráfico de red propio y solo lee los datos de Claude Code: nunca escribe en `~/.claude`. |

## Instalar

Con **macOS 14 o superior**, en la Terminal:

```sh
curl -fsSL https://raw.githubusercontent.com/MarioB03/Taller/main/scripts/get.sh | bash
```

Descarga la última versión y la deja en `/Applications/Taller.app`, o en `~/Applications/Taller.app`
si tu usuario no puede escribir en `/Applications`. No hace falta Xcode. Necesitas tener
[Claude Code](https://docs.anthropic.com/en/docs/claude-code) instalado (`claude` en el `PATH`).

### Actualizaciones

Taller comprueba sola si hay versión nueva y avisa con las novedades; también desde
*Taller › Buscar actualizaciones…*. **Nunca se instala sola**: al aceptar se reabre y las
sesiones se retoman como al reabrirla a mano. Se desactiva en Ajustes › *Buscar actualizaciones
automáticamente*.

> [!NOTE]
> La app no está firmada con una cuenta de desarrollador de Apple, sino con un certificado propio
> que es siempre el mismo, así que macOS conserva el permiso de Spotify o Música entre
> actualizaciones. Si la instaló un administrador en `/Applications` y la usa otro usuario,
> actualizar pide credenciales de administrador.

## Primeros pasos

1. <kbd>⌘</kbd><kbd>N</kbd> abre el buscador de proyectos: tus recientes y las carpetas de
   `~/Desarrollo` (se cambia en Ajustes). <kbd>↵</kbd> abre una sesión de Claude Code ahí;
   <kbd>⌘</kbd><kbd>↵</kbd>, en un worktree nuevo.
2. Repite con otros proyectos. Cada sesión es una terminal real con Claude Code dentro, y la
   barra lateral te dice qué hace cada una: *Pensando*, `Bash · swift test`, *Compactando*…
3. Cuando una necesite algo, la verás en **Necesitan tu atención**, en el icono del Dock y en la
   barra de menús. <kbd>⌘</kbd><kbd>⇧</kbd><kbd>A</kbd> y a contestar.
4. Al cerrar y reabrir Taller, cada sesión retoma su conversación.

## Funciones

Cada apartado se despliega con el detalle completo.

### Sesiones

<details>
<summary><b>Nueva sesión y repos a varios niveles</b> — <kbd>⌘</kbd><kbd>N</kbd> busca en tus recientes y en el árbol de proyectos</summary>

<br>

El buscador lista tus recientes y las subcarpetas de la carpeta de proyectos elegida en Ajustes
(por defecto `~/Desarrollo`). <kbd>↵</kbd> abre, <kbd>⌘</kbd><kbd>↵</kbd> abre en un worktree y
*Otra carpeta…* abre el Finder.

Si tus repos no cuelgan directamente de la carpeta de proyectos (`Empresa/iOS/Apps/tienda`), con
el buscador vacío <kbd>→</kbd> despliega la carpeta resaltada y <kbd>←</kbd> la pliega o sube a la
que la contiene; <kbd>↵</kbd> abre la sesión en la carpeta resaltada, sea o no un repo. Al escribir
salen además, bajo *Más adentro*, los repos que coincidan por nombre, ruta o rama. Esa búsqueda se
hace una vez al empezar a escribir: baja hasta 6 niveles, no entra en un repo ni en carpetas
ocultas, paquetes, `node_modules`, `Pods`, `build` y parecidas, y no sigue symlinks. Todo es de
solo lectura.
</details>

<details>
<summary><b>Proyectos en la barra lateral</b> — el mismo árbol de <kbd>⌘</kbd><kbd>N</kbd>, siempre a mano</summary>

<br>

Debajo de las sesiones, una sección con la ruta de la carpeta de proyectos (`~/Desarrollo`) que se
despliega con un clic. Un clic despliega o pliega una carpeta; doble clic sobre un repo abre una
sesión nueva ahí, igual que el botón **+** que sale al pasar el ratón o clic derecho › *Nueva sesión
aquí* (también en una carpeta que no es un repo). Un repo con sesión abierta lleva un punto y un
clic va a ella. Viene plegada y así no lee nada del disco; cada nivel se lista al abrirlo y se pone
al día al volver a abrirlo o al volver a Taller. Solo lectura.
</details>

<details>
<summary><b>Varias sesiones del mismo proyecto</b> — <code>ACME2</code>, <code>ACME2 · 2</code>…</summary>

<br>

<kbd>⌘</kbd><kbd>N</kbd> sobre una carpeta que ya tiene sesión abre otra en la misma carpeta; en la
barra lateral salen como `ACME2`, `ACME2 · 2`… Al reabrir Taller cada una retoma su conversación;
una que comparte carpeta y no tiene conversación guardada empieza de cero.
</details>

<details>
<summary><b>Renombrar y tema de la sesión</b> — un nombre propio y de qué va cada conversación</summary>

<br>

- **Renombrar**: clic derecho en una sesión › *Renombrar…* (o menú Sesión) le da un nombre propio
  en la barra lateral, los menús y los avisos; vacío vuelve al de la carpeta. La ayuda de la fila
  sigue diciendo la carpeta.
- **Tema**: debajo del nombre, el título que Claude Code le pone a la conversación o, si aún no
  tiene, tu último prompt. La ayuda de la fila muestra los dos completos.
</details>

<details>
<summary><b>Retomar conversaciones</b> — <kbd>⌘</kbd><kbd>⇧</kbd><kbd>R</kbd> abre cualquier conversación antigua del proyecto</summary>

<br>

También con <kbd>⌘</kbd><kbd>K</kbd> o clic derecho › *Retomar otra conversación…*. Lista las
conversaciones guardadas de la carpeta de la sesión (título y último prompt, de la más reciente a
la más antigua) y abre la elegida en una sesión nueva con `claude --resume`. Si ya está abierta en
otra sesión, va a ella. Se lee de `~/.claude/projects`, solo lectura.
</details>

<details>
<summary><b>Argumentos por repo</b> — p. ej. <code>--model opus</code> solo en un proyecto</summary>

<br>

Clic derecho en una sesión › *Argumentos de Claude Code…*. Se añaden tal cual a la orden `claude`
y se aplican la próxima vez que se abra.
</details>

<details>
<summary><b>Cerrar y guardar</b> — qué pasa con los procesos y con <code>sessions.json</code></summary>

<br>

- **Cerrar una sesión** mata todos los procesos de la terminal, también los que se separaron con
  `setsid()` mientras sigan colgando de ella. Lo que se desliga del todo (un demonio con doble
  `fork`) queda fuera.
- **Sesiones guardadas**: `sessions.json` deja la versión anterior en `sessions.json.bak`; si el
  fichero se corrompe, Taller lo aparta y recupera esa copia.
</details>

### Atención y permisos

<details open>
<summary><b>Necesitan tu atención</b> — un grupo propio para lo que te espera</summary>

<br>

Cada sesión muestra desde cuándo espera (`· hace 4 min`). También entra una sesión cuyo turno ha
fallado por un error de la API (límite de uso, autenticación…), con el motivo y su aviso. El icono
del **Dock** muestra cuántas sesiones esperan tu respuesta.

Los subagentes no avisan: con subagentes en segundo plano, el "Ha terminado" llega una sola vez,
cuando el agente principal acaba sin ninguno pendiente. Un permiso que pida un subagente sí avisa.
</details>

<details>
<summary><b>Permisos sin ir a la terminal</b> — <i>Permitir</i> y <i>Denegar</i> en la fila y en el aviso</summary>

<br>

Cuando Claude Code pide permiso para una herramienta, la fila de la sesión dice qué pide
(`Bash · git push`) y trae *Permitir* y *Denegar*; el aviso del sistema, los mismos botones. Taller
escribe en la terminal lo que pulsarías tú: <kbd>↵</kbd> (la opción "Yes" del diálogo, solo esta
vez) o <kbd>Esc</kbd> ("No").

- Cada botón responde solo a su petición: si ya la contestaste en la terminal o llegó otra, no
  hace nada, y el aviso se retira solo.
- El comando solo se enseña si no hay duda de que es el que pide permiso (con varias herramientas
  a la vez, sale el texto de Claude Code).
- **Sin botones**, y hay que ir a la terminal: para "Yes, and don't ask again", para aprobar un
  plan o responder una pregunta (ahí <kbd>↵</kbd> haría otra cosa) y si pulsaste una tecla en la
  terminal desde que empezó la herramienta (el aviso podría ser de un diálogo ya contestado).
</details>

<details>
<summary><b>Barra de menús</b> — tus sesiones desde cualquier app</summary>

<br>

Un icono de terminal, relleno y con el número cuando alguna sesión espera tu respuesta. Su menú
lista las sesiones, las que esperan primero, con lo que hace cada una; elegir una trae la ventana
delante y va a ella. También *Nueva sesión…*, *Mostrar Taller*, el uso del día, *Estadísticas…* y
*Salir*. Se quita en Ajustes › *Mostrar icono en la barra de menús*.
</details>

### Contexto y uso

<details open>
<summary><b>% de contexto</b> — el mismo número que la statusline de Claude Code</summary>

<br>

La barra superior y la fila de la sesión muestran el % de la ventana de contexto que ocupa la
conversación:

| Uso | Color | Qué ofrece el chip |
|---|---|---|
| < 50 % | normal | — |
| 50–70 % | amarillo | — |
| 70–85 % | naranja | *Compactar* (`/compact`) |
| ≥ 85 % | rojo | *Compactar*, *Guardar un handoff* (`/handoff`, si tienes esa skill u orden en `~/.claude`) y *Empezar conversación nueva* (`/clear`, pide confirmación) |

Es el mismo % que Claude Code da a su statusline (`context_window.used_percentage`), que ya cuenta
con la ventana de auto-compactado (también con `"autoCompactWindow": "auto"`). Para recibirlo,
Taller pone en sus sesiones su propia statusline, que se lo pasa a la app y después ejecuta la tuya
(la del proyecto o la de `~/.claude/settings.json`, con el mismo JSON), así que en la terminal se ve
igual; sin statusline propia no sale nada.

Hasta que llega ese dato, o con versiones antiguas de Claude Code, Taller lo calcula con los tokens
del transcript local (solo lectura) sobre la ventana de Ajustes (200k o 1M; si una conversación pasa
de 200k se cuenta sobre 1M). La ayuda da el desglose de tokens (entrada, salida, caché).

Mientras Claude Code **compacta** (`/compact` o automático), la sesión lo dice en vez de
"Pensando", y el % se actualiza al terminar.
</details>

<details>
<summary><b>Uso del día</b> — <code>Hoy 3,4 M</code> en el pie de la barra lateral</summary>

<br>

Son los tokens nuevos (entrada, salida y caché escrita) de Claude Code desde las 00:00, también lo
lanzado fuera de Taller y los subagentes. La ayuda da el desglose y los proyectos con más uso. Se
lee de `~/.claude/projects`, solo lectura. Un clic abre las Estadísticas.
</details>

<details>
<summary><b>Estadísticas</b> — <kbd>⌘</kbd><kbd>⇧</kbd><kbd>U</kbd>: heatmap, rachas, horas, proyectos, modelos, herramientas</summary>

<br>

También desde el menú Ver, <kbd>⌘</kbd><kbd>K</kbd>, un clic en `Hoy N` o la barra de menús. Ocupan
la zona de las terminales (que siguen vivas debajo; <kbd>Esc</kbd>, la ✕,
<kbd>⌘</kbd><kbd>⇧</kbd><kbd>U</kbd> o elegir una sesión vuelven a ellas) con el uso de Claude Code
en este Mac, también fuera de Taller y los subagentes, para **Hoy, 7 días, 30 días o el último año**:

- tokens nuevos frente al periodo anterior hasta la misma hora, caché leída, prompts,
  conversaciones, tiempo con Claude trabajando y parte de subagentes;
- heatmap del último año con rachas y día récord;
- barras por hora, día o mes, y a qué horas trabajas (últimos 90 días);
- reparto por proyecto, modelo y herramienta;
- el bloque de 5 h en curso;
- las conversaciones más grandes (doble clic la retoma en una sesión).

Todo sale de `~/.claude/projects`, solo lectura y sin red. La primera vez tarda unos segundos en
leerlo y luego solo lee lo añadido. Lo leído se guarda en
`~/Library/Application Support/Taller/usage-stats-cache.plist` (nunca en `~/.claude`), así que al
volver a abrir Taller las cifras salen al momento; borrarla solo hace que se lea todo otra vez.

Algunas cifras son aproximadas:

- *Proyecto*: la carpeta donde se abrió la conversación, aunque Claude haga `cd` después.
- *Claude trabajando*: de cada prompt al último mensaje de Claude antes del siguiente prompt,
  cortando en huecos de más de 10 min sin mensajes (esperas de permisos, pausas).
- *Bloque de 5 h*: como ccusage, empieza en la hora en punto del primer mensaje sin bloque activo;
  no es el límite oficial del plan.
</details>

### Git

<details open>
<summary><b>Estado de la rama</b> — <code>●</code> cambios sin commitear, <code>↑2 ↓1</code> por subir y bajar</summary>

<br>

Junto a la rama, `●` si hay cambios sin commitear y `↑2 ↓1` con los commits por subir y por bajar
respecto a la rama remota (sin `fetch`: con lo que git ya sabe).
</details>

<details>
<summary><b>Panel de cambios</b> — <kbd>⌘</kbd><kbd>⇧</kbd><kbd>D</kbd>: los ficheros tocados y su diff</summary>

<br>

O clic en `+N −M · K ficheros`. A la derecha, los ficheros sin commitear de la sesión con foco
respecto a `HEAD` y el diff del elegido. Sigue al foco y se actualiza cuando cambia el estado de git
de la sesión (↻ para forzarlo). **Solo para mirar**: no hace stage, commit ni descarta. Doble clic
abre el fichero; clic derecho › Mostrar en Finder. Los renombres salen como borrado + nuevo; diffs
de más de 3 000 líneas o 512 KB se cortan.
</details>

<details>
<summary><b>Worktrees</b> — una sesión por rama, en una carpeta hermana</summary>

<br>

Clic derecho en una sesión › *Nueva sesión en un worktree…* (o menú Sesión, o
<kbd>⌘</kbd><kbd>K</kbd>) crea `git worktree add` en una carpeta hermana (`ACME2` + `feat/login` →
`ACME2-feat-login`), con la rama nueva desde la actual si no existe (si solo está en el remoto,
parte de ella y la sigue; no hace `fetch`), y abre una sesión en él con los mismos argumentos de
Claude Code. *Cerrar y eliminar worktree…* cierra la sesión y hace `git worktree remove` (git se
niega si hay cambios sin commitear; la rama se conserva).
</details>

<details>
<summary><b>Aviso de choques</b> — dos sesiones han editado el mismo fichero</summary>

<br>

Si Claude Code edita en una sesión un fichero que otra sesión ya había editado, las dos filas llevan
un triángulo naranja con el fichero y la otra sesión (`AppModel.swift también lo editó ACME2 · 2`),
y sale un aviso del sistema la primera vez por fichero. Clic derecho › *Ir a ACME2 · 2* lleva a la
otra; *Nueva sesión en un worktree…* separa el trabajo. Solo avisa: nunca frena a Claude Code.

- Cuenta lo que Claude Code edita con Edit, MultiEdit, Write y NotebookEdit. No ve lo que cambia
  un `Bash` (`sed -i`, `git checkout`…), la shell auxiliar ni un editor externo.
- Se compara la ruta completa: dos worktrees del mismo repo nunca chocan.
- Una sesión deja de tener un fichero cuando git deja de verlo cambiado (commit o descartado), al
  empezar otra conversación (`/clear`, retomar otra) o al cerrarla. Un fichero nuevo sin
  seguimiento se queda hasta que cambia la conversación.
</details>

### Terminal

<details>
<summary><b>Pantalla dividida y shell auxiliar</b> — <kbd>⌘</kbd><kbd>D</kbd> y <kbd>⌘</kbd><kbd>J</kbd></summary>

<br>

- <kbd>⌘</kbd><kbd>D</kbd> divide la pantalla; <kbd>⌘</kbd><kbd>[</kbd> <kbd>⌘</kbd><kbd>]</kbd> o
  <kbd>⌘</kbd><kbd>⌥</kbd><kbd>←</kbd> <kbd>⌘</kbd><kbd>⌥</kbd><kbd>→</kbd> cambian de panel.
- <kbd>⌘</kbd><kbd>J</kbd> muestra una shell normal en la carpeta de la sesión, debajo de Claude
  Code, para tests o git. Ocultarla no la cierra; se cierra con la sesión o con `exit`. Un clic
  elige qué terminal tiene el teclado.
</details>

<details>
<summary><b>Rutas y URL clicables</b> — <kbd>⌘</kbd>+clic enseña <code>Sources/App.swift:42</code> al lado de la terminal, en esa línea</summary>

<br>

Con <kbd>⌘</kbd> pulsado, la ruta o la URL bajo el puntero se subraya y un clic la abre.

- **Visor de ficheros**: <kbd>⌘</kbd>+clic en una ruta la enseña en un panel a la derecha, de
  solo lectura. Un fichero de texto sale con números de línea y colores de sintaxis y, si la ruta
  traía línea, salta a ella y la resalta; se puede seleccionar texto de varias líneas y buscar con
  <kbd>⌘</kbd><kbd>F</kbd> (con el foco en el texto). El Markdown sale con formato (un botón lo
  cambia a texto), las imágenes y los PDF se ven en el panel, y una carpeta se lista (carpetas
  primero, ocultos incluidos) y se puede ir entrando, subir y volver atrás. Lo que cambie en disco
  se recarga solo. Binarios y ficheros de texto de más de 2 MB no se enseñan: el panel ofrece
  abrirlos en el editor o en Finder. Una ruta que ya no existe abre el panel diciéndolo.
- El visor es de cada sesión: al cambiar de sesión se ve el suyo. Su borde izquierdo se arrastra
  para cambiar el ancho (doble clic lo devuelve al estándar) y <kbd>Esc</kbd> lo cierra. Comparte
  sitio con el panel de cambios: abrir uno cierra el otro.
- También abren el visor las URL `file://` (las rutas que Claude Code escribe como enlace), con
  línea `:42` o `#L42`.
- <kbd>⌘</kbd><kbd>⌥</kbd>+clic abre la ruta en tu editor, como antes del visor.
- Las rutas relativas (`Sources/App.swift`) se buscan en la carpeta de la sesión, o en la que diga
  la shell si la anuncia con OSC 7. Solo las que existen son enlaces, y hacen falta una `/` o un `~`
  para que se detecten (`App.swift:42` a secas no).
- Con línea (`Sources/App.swift:42` o `:42:7`) y <kbd>⌘</kbd><kbd>⌥</kbd>, el fichero se abre en esa línea si tu editor por
  defecto para ese tipo es VS Code (o VSCodium o Cursor), Zed, Xcode, IntelliJ IDEA o Android
  Studio; con otro editor se abre sin la línea.
- **Un clic nunca ejecuta nada**: solo se abren texto, código e imágenes (la misma regla que en el
  panel de cambios); ejecutables, scripts, `.app`, carpetas y tipos desconocidos se señalan en
  Finder.
- Las URL `http(s)` y `mailto` van a su aplicación; otros esquemas piden confirmación.
</details>

<details>
<summary><b>Ficheros e imágenes</b> — arrastra o pega una captura y Claude Code la recibe</summary>

<br>

Arrastrar ficheros o pegarlos con <kbd>⌘</kbd><kbd>V</kbd> después de copiarlos en Finder escribe
sus rutas. Una imagen que no es un fichero (la miniatura de una captura, una imagen arrastrada o
copiada de un navegador) se guarda en PNG en `$TMPDIR/Taller/imagenes` y se pega su ruta, que Claude
Code adjunta como imagen. Esas copias se borran a los 7 días (y macOS vacía la carpeta al
reiniciar). Con texto en el portapapeles, <kbd>⌘</kbd><kbd>V</kbd> pega el texto como siempre.
</details>

<details>
<summary><b>Buscador, prompts rápidos e historial</b> — <kbd>⌘</kbd><kbd>K</kbd> y <kbd>⌘</kbd><kbd>F</kbd></summary>

<br>

- <kbd>⌘</kbd><kbd>K</kbd> busca sesiones y acciones. Con Claude Code abierto, ofrece además enviar
  `/compact`, `/clear`, `/cost` y los prompts que guardes en Ajustes (uno por línea) a la sesión
  con foco.
- <kbd>⌘</kbd><kbd>F</kbd> busca en el scrollback de la terminal con foco.
- **Historial** (Ajustes): cada terminal guarda 10.000 líneas para subir a leer y buscar (1.000,
  5.000, 10.000 o 50.000). Se aplica sin reabrir; al reducirlo se pierden las más antiguas.
</details>

### Música

<details>
<summary><b>Reproductor de Spotify y Apple Music</b> — portada, progreso y controles al pie de la barra lateral</summary>

<br>

Una tarjeta que controla la app de Spotify o la de Música instalada en el Mac: portada (clic para
ampliarla), canción, artista y álbum, barra de progreso arrastrable y botones anterior,
reproducir/pausar y siguiente. La tarjeta toma el color dominante de la portada.

- Funciona con **Apple Events** (AppleScript) contra la app local; no usa ninguna API web ni
  ninguna cuenta.
- **Ajustes › Música** elige qué se controla: Ninguno, Spotify, Apple Music o los dos (por
  defecto). Con los dos, la tarjeta muestra el que suena; si suenan ambos, el último que empezó.
- **Solo aparece cuando hay algo que mostrar**: la app de música abierta y conectada. Con la app
  cerrada, sin permiso o con «Ninguno», no ocupa sitio.
- La primera vez, con la app de música abierta, la tarjeta ofrece **Conectar con…** (macOS pide
  permiso de Automatización). La ✕ quita esa invitación para siempre; se puede conectar después
  desde Ajustes › Música, que también enlaza a Ajustes del Sistema › Privacidad y seguridad ›
  Automatización si el permiso está denegado (o bloqueado por la gestión del Mac de empresa).
- Taller **nunca abre la app de música**: si está cerrada no le envía nada.
- No hace polling de fondo: escucha las notificaciones `com.spotify.client.PlaybackStateChanged` y
  `com.apple.Music.playerInfo`, y solo consulta la posición una vez por segundo mientras la ventana
  está a la vista y suena.
- La portada de Apple Music la entrega la propia app en local (sin red). Algunas canciones de
  streaming que no están en la biblioteca no la dan: la tarjeta sale con una portada neutra.
</details>

### Ajustes y registro

- **Apariencia**: oscura (por defecto), clara o la del sistema.
- **Tamaño del texto** de las terminales: <kbd>⌘</kbd><kbd>+</kbd> <kbd>⌘</kbd><kbd>−</kbd>
  <kbd>⌘</kbd><kbd>0</kbd>.
- **Registro de errores**: `~/Library/Application Support/Taller/taller.log` (Ajustes › Mostrar en
  Finder). Solo local; rota a `taller.log.1` al pasar de 512 KB.

## Atajos

| Atajo | Qué hace |
|---|---|
| <kbd>⌘</kbd><kbd>N</kbd> | Nueva sesión (<kbd>↵</kbd> abre, <kbd>⌘</kbd><kbd>↵</kbd> en un worktree, <kbd>→</kbd> <kbd>←</kbd> despliegan y pliegan carpetas) |
| <kbd>⌘</kbd><kbd>1</kbd> … <kbd>⌘</kbd><kbd>9</kbd> | Ir a la sesión N |
| <kbd>⌘</kbd><kbd>K</kbd> | Buscador de sesiones, acciones y prompts rápidos |
| <kbd>⌘</kbd><kbd>⇧</kbd><kbd>A</kbd> | Ir a la siguiente sesión que espera tu respuesta |
| <kbd>⌘</kbd><kbd>D</kbd> | Dividir pantalla (<kbd>⌘</kbd><kbd>[</kbd> <kbd>⌘</kbd><kbd>]</kbd> o <kbd>⌘</kbd><kbd>⌥</kbd><kbd>←</kbd> <kbd>⌘</kbd><kbd>⌥</kbd><kbd>→</kbd> cambian de panel) |
| <kbd>⌘</kbd><kbd>J</kbd> | Mostrar u ocultar la shell auxiliar de la sesión |
| <kbd>⌘</kbd><kbd>⇧</kbd><kbd>D</kbd> | Mostrar u ocultar el panel de cambios |
| <kbd>⌘</kbd><kbd>⇧</kbd><kbd>R</kbd> | Retomar una conversación antigua del proyecto |
| <kbd>⌘</kbd><kbd>⇧</kbd><kbd>U</kbd> | Estadísticas (otra vez para volver a las sesiones) |
| <kbd>⌘</kbd><kbd>F</kbd> | Buscar en la terminal (<kbd>↵</kbd> / <kbd>⌘</kbd><kbd>G</kbd> más arriba, <kbd>⇧</kbd><kbd>↵</kbd> / <kbd>⌘</kbd><kbd>⇧</kbd><kbd>G</kbd> más abajo, <kbd>Esc</kbd> cierra) |
| <kbd>⌘</kbd><kbd>+</kbd> <kbd>⌘</kbd><kbd>−</kbd> <kbd>⌘</kbd><kbd>0</kbd> | Tamaño del texto de las terminales |
| <kbd>⌘</kbd>+clic | Ver la ruta bajo el puntero en el panel de la derecha, o abrir la URL |
| <kbd>⌘</kbd><kbd>⌥</kbd>+clic | Abrir la ruta bajo el puntero en tu editor (o en Finder) |
| <kbd>⌘</kbd><kbd>W</kbd> | Cerrar la sesión con foco |

## Cómo funciona

Cada sesión es una terminal ([SwiftTerm](https://github.com/migueldeicaza/SwiftTerm)) que arranca
`claude` con un fichero de ajustes propio de Taller (`--settings`): tus ajustes de
`~/.claude/settings.json` no se tocan. Ese fichero engancha los hooks de Claude Code y la
statusline a `taller-hook`, un ejecutable mínimo que reenvía cada evento a la app por un socket Unix
local y sale enseguida, pase lo que pase, para no retrasar nunca a Claude Code.

```mermaid
flowchart LR
    subgraph Sesión
        CC["claude<br/>--settings de Taller"]
    end
    CC -- "hooks<br/>(permiso, stop, compactar…)" --> H["taller-hook"]
    CC -- "statusline" --> H
    H -- "socket Unix local" --> T["Taller"]
    H -. "ejecuta tu statusline<br/>con el mismo JSON" .-> S["tu statusline"]
    P[("~/.claude/projects")] -. "solo lectura" .-> T
    T -- "↵ / Esc al pulsar<br/>Permitir o Denegar" --> CC
```

Los transcripts de `~/.claude/projects` se leen para el uso, las estadísticas, el tema de la sesión
y retomar conversaciones, **siempre en solo lectura**.

### Qué guarda Taller en tu Mac

| Ruta | Qué es |
|---|---|
| `~/Library/Application Support/Taller/sessions.json` | Sesiones abiertas (con copia en `.bak`) |
| `~/Library/Application Support/Taller/usage-stats-cache.plist` | Caché de las estadísticas; se puede borrar |
| `~/Library/Application Support/Taller/taller.log` | Registro de errores, solo local |
| `$TMPDIR/Taller/imagenes` | Imágenes pegadas en la terminal; se borran a los 7 días |

## Privacidad y red

**Taller no hace tráfico de red propio**, con dos excepciones aprobadas:

<details>
<summary><b>Comprobar actualizaciones</b> — <code>appcast.xml</code> de las releases de GitHub</summary>

<br>

Para saber si hay versión nueva, Taller descarga de vez en cuando (y al pulsar *Buscar
actualizaciones…*) el fichero `appcast.xml` de la última release de `github.com/MarioB03/Taller`.
El zip de la versión solo se descarga cuando aceptas instalarla. No se envía ningún dato tuyo ni del
Mac (el perfil de sistema de Sparkle está desactivado). La comprobación automática se quita en
Ajustes. Código: `Taller/Model/UpdaterModel.swift`. Diseño:
[`versiones-y-actualizaciones`](docs/superpowers/specs/2026-12-09-versiones-y-actualizaciones-design.md).
</details>

<details>
<summary><b>Portadas de Spotify</b> — solo desde <code>*.scdn.co</code>, sin cookies y en memoria</summary>

<br>

Descargar la portada del disco que suena en Spotify desde la URL que da su app, y solo si el host
es `i.scdn.co` o termina en `.scdn.co` (cualquier otro host se ignora). Se descarga sin cookies, sin
credenciales, sin caché en disco y con un máximo de 2 MB, y se guarda solo en memoria. Código:
`Taller/Spotify/ArtworkLoader.swift`, con la lista blanca en `TallerCore` (`ArtworkPolicy`). Diseño:
[`reproductor-spotify`](docs/superpowers/specs/2026-12-07-reproductor-spotify-design.md).
</details>

## Desarrollo

Requisitos: macOS 14+, Xcode con Swift 6 y [XcodeGen](https://github.com/yonaskolb/XcodeGen)
(`brew install xcodegen`).

```sh
xcodegen generate                                         # genera Taller.xcodeproj desde project.yml
xcodebuild -project Taller.xcodeproj -scheme Taller build # o ábrelo en Xcode, esquema Taller
swift test --package-path Packages/TallerCore             # tests de la lógica
scripts/install.sh                                        # compila en Release e instala
```

`install.sh` sustituye la Taller instalada (mismas carpetas que `get.sh`). Si Taller está abierta,
avisa y no toca nada; si la compilación falla, la versión instalada se queda como estaba. Después
de cada ronda de cambios, pasa la [lista de comprobación manual](docs/checklist-manual.md).

> [!IMPORTANT]
> La primera vez que compiles en Xcode, pulsa **Trust & Enable** cuando pregunte por el plugin
> `SwiftTermBuildInfoPlugin` (una sola vez). Hasta entonces, las compilaciones por línea de
> comandos fallan en la validación del plugin. No se usan flags `-skip...`.

| Carpeta | Qué hay |
|---|---|
| `Packages/TallerCore` | La lógica, sin interfaz y con sus tests |
| `Packages/TallerCore/Sources/taller-hook` | El puente entre los hooks de Claude Code y la app |
| `Taller/` | La app: modelo, terminal, interfaz y reproductor |
| `scripts/` | Instalar, publicar, firmar y generar el icono |
| `docs/` | Lista de comprobación manual, specs y planes de diseño |

**Icono**: `Taller/Assets.xcassets/AppIcon.appiconset` se genera con `swift scripts/make-icon.swift`
(ventanas de terminal superpuestas, dibujadas con CoreGraphics). Para cambiarlo, edita el script y
vuelve a ejecutarlo.

**Publicar una versión**: ramas, `release.sh`, clave de Sparkle y certificado de firma, en
[docs/publicar.md](docs/publicar.md).

## Contribuir

Las PRs son bienvenidas, contra `develop`. Cómo preparar el entorno, dónde va cada cosa y qué se
espera de una PR está en [CONTRIBUTING.md](CONTRIBUTING.md). Para una idea grande, abre antes un
[issue de propuesta](https://github.com/MarioB03/Taller/issues/new/choose).

<div align="center">
<br>
<sub>Hecha con SwiftUI, SwiftTerm y Sparkle, para quien tiene más de una conversación con Claude a la vez.</sub>
</div>
