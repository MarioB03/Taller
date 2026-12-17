# Lista de comprobación manual

Qué probar a mano después de cada ronda de cambios, con la app instalada con `scripts/install.sh`.
Copia la lista, marca lo que pase y anota lo que falle en el commit o en la memoria del proyecto.

## Instalación

- [ ] `scripts/install.sh` con Taller abierta: avisa y no toca la app instalada.
- [ ] Con Taller cerrada: instala, dice dónde (`/Applications` o `~/Applications`) y la versión, y esa app arranca.
- [ ] Tras arrancarla, `~/Library/Application Support/Taller/claude-settings.json` apunta al `taller-hook` de la app instalada.
- [ ] Con el certificado (`scripts/crear-certificado.sh`), `install.sh` dice *Firmando con "Taller (firma local)"…* y `codesign -dr - /Applications/Taller.app` muestra `certificate leaf = H"…"`, no un `cdhash`.
- [ ] Tras instalar otra vez, macOS no vuelve a pedir el permiso de Spotify o Música (solo la primera vez con la firma nueva).

## Permisos desde fuera de la terminal

- [ ] Claude Code pide permiso para un `Bash` (p. ej. `git push --dry-run`): la fila enseña `Bash · git push…` con *Permitir* y *Denegar*.
- [ ] *Permitir* en la fila: el diálogo de Claude Code elige "Yes" (solo esta vez), la herramienta se ejecuta y los botones desaparecen.
- [ ] *Denegar*: el diálogo se cierra con "No" y Claude Code pide qué hacer en su lugar.
- [ ] Con Taller en segundo plano, el aviso del sistema trae *Permitir* y *Denegar* (en *Opciones* o al pasar el ratón) y responden sin traer la ventana delante.
- [ ] Contestar en la terminal quita los botones de la fila y retira el aviso del Centro de Notificaciones.
- [ ] Aprobar un plan (modo plan) o una pregunta de Claude Code no saca botones.
- [ ] Con dos herramientas a la vez (p. ej. un subagente), la fila enseña el texto de Claude Code y no un comando.

## Ficheros e imágenes en la terminal

- [ ] Arrastrar un fichero de Finder escribe su ruta; con espacios, entre comillas.
- [ ] ⌘C en Finder y ⌘V en la terminal pega la ruta, no solo el nombre.
- [ ] Captura al portapapeles (⌃⇧⌘4) y ⌘V: pega `/var/folders/…/Taller/imagenes/imagen-….png` y Claude Code lo adjunta como imagen.
- [ ] Arrastrar la miniatura de una captura o una imagen desde Safari hace lo mismo.
- [ ] ⌘V con texto normal sigue pegando el texto.

## Sesiones y estado

- [ ] ⌘N: salen los recientes y las subcarpetas de la carpeta actual de la barra lateral (por defecto `~/Desarrollo`); ↵ abre la sesión; "Otra carpeta…" abre el Finder en esa carpeta. Tras moverse con la ruta, el siguiente ⌘N ya lista la nueva.
- [ ] Ajustes ya no tiene "Carpeta de proyectos".
- [ ] ⌘N con el buscador vacío: una carpeta que no es un repo muestra una flecha a la derecha; → la despliega (sus subcarpetas salen debajo, más adentro), otra → baja a la primera hija, ← la pliega y ← sobre una hija sube a su carpeta. El resaltado no salta al desplegar. Los repos no tienen flecha y → no hace nada sobre ellos.
- [ ] ⌘N con las carpetas de primer nivel también en recientes (abre antes una sesión en cada una): siguen saliendo bajo la carpeta de proyectos con su flecha y se despliegan; al desplegarlas, un repo que está en recientes también sale dentro. Un repo de primer nivel reciente sale solo en "Recientes". Al escribir, ninguna carpeta sale dos veces.
- [ ] ⌘N: clic en la flecha despliega y pliega sin abrir sesión; clic en el resto de la fila abre la sesión. Una carpeta sin subcarpetas pierde la flecha y dice "sin subcarpetas".
- [ ] ⌘N: ↵ sobre una carpeta de cualquier nivel (repo o no) abre la sesión ahí; ⌘↵ sobre un repo de un nivel interior con sesión abierta abre la hoja de worktree.
- [ ] ⌘N escribiendo: primero salen los recientes y el primer nivel como antes, y debajo, en "Más adentro", los repos de niveles interiores con su ruta relativa y su rama; se puede buscar por un trozo de la ruta (`ios tienda`). ← y → mueven el cursor del texto. Al borrar el texto vuelve el árbol tal como estaba.
- [ ] ⌘N con una carpeta de proyectos grande (por ejemplo la de usuario): escribir no bloquea la ventana y esc cierra al momento aunque la búsqueda no haya acabado.
- [ ] ⌘K: ← y → siguen moviendo el cursor del campo de búsqueda.
- [ ] Barra lateral, primera vez: debajo de las sesiones sale solo el título «Abrir proyecto», plegado. Un clic lo despliega y lista el primer nivel; plegarlo y reabrir Taller lo recuerda.
- [ ] Proyectos en la barra lateral: un clic en una carpeta que no es un repo la despliega y otro la pliega, sin abrir sesión; una carpeta sin subcarpetas pierde la flecha. Al cuarto o quinto nivel los nombres siguen leyéndose (la sangría deja de crecer) y los largos se recortan.
- [ ] Proyectos en la barra lateral: un clic sobre un repo sin sesión no hace nada; doble clic abre una sesión nueva ahí y la terminal recibe el teclado. El botón + (al pasar el ratón) y clic derecho › *Nueva sesión aquí* hacen lo mismo, también en una carpeta que no es un repo; un doble clic sobre el + abre una sola sesión.
- [ ] Proyectos en la barra lateral: un repo con sesión abierta lleva un punto; un clic va a esa sesión y doble clic abre otra (`Nombre · 2`). Al cerrar la sesión el punto desaparece. Clic derecho › *Mostrar en Finder* señala la carpeta.
- [ ] Proyectos en la barra lateral: los repos muestran la rama cuando cabe junto al nombre. Crear una carpeta fuera de Taller y volver a la app (o plegar y desplegar su carpeta) la hace aparecer.
- [ ] Proyectos en la barra lateral con muchas filas desplegadas: la lista se desplaza junto con las sesiones, que siguen arriba; el reproductor y el pie no se mueven ni se encogen.
- [ ] Ruta de «Abrir proyecto»: encima del árbol sale `⌂ › Desarrollo` en una cápsula suave. El botón de carpeta de la derecha abre «Entrar en…» con las subcarpetas (repos con su rama); elegir una cambia la ruta y el árbol al momento.
- [ ] Ruta: pinchar un trozo intermedio abre sus hermanas con ✓ en la suya; elegir la marcada sube ahí y otra lleva a esa. Debajo salen "Recientes" (lleva a ellos) y "Otra carpeta…" (Finder; elegir una se mueve ahí, sin abrir sesión). ⌂ lleva directo a `~`.
- [ ] Ruta fuera de `~` (p. ej. `/Volumes/...` u "Otra carpeta…" › `/tmp`): empieza en `/`.
- [ ] Ruta de más de 4 trozos: aparece `…` y su menú lleva a los ocultos; la casa y el último siguen visibles y el último se recorta si no cabe.
- [ ] Ruta en una carpeta sin subcarpetas: el botón de entrar sale deshabilitado y el árbol dice "Esta carpeta no tiene subcarpetas".
- [ ] Cerrar Taller, borrar la carpeta actual y reabrir: aparece la primera carpeta de más arriba que exista. Igual al volver a Taller tras borrarla con la app abierta.
- [ ] Primera vez tras actualizar con una "Carpeta de proyectos" antigua personalizada: la ruta empieza en ella.
- [ ] Ruta en tema claro: la cápsula, los trozos y el botón se leen bien.
- [ ] Sesión de terminal abierta en `~/Desarrollo`, `cd Taller`: la fila pasa al proyecto Taller y se llama Taller; `cd ..` la devuelve. Con un nombre propio, el nombre no cambia (el grupo sí).
- [ ] Sesión de terminal tras un `cd`: cerrar y reabrir Taller la arranca en la última carpeta. Si esa carpeta se ha borrado (`cd $(mktemp -d)` y borrarla), arranca en la primera madre que exista.
- [ ] `(cd sub && ls)` en una terminal: la fila no cambia. Escribir `zsh`, hacer `cd` y `exit`: la fila vuelve a la carpeta de la shell de fuera.
- [ ] Con zoxide (`--cmd cd`) u otra función `cd`, la ruta de la barra sigue entrando en la carpeta elegida.
- [ ] Sesión de Claude Code: tras salir de Claude y hacer `cd` en su shell, la fila no cambia. Terminal con un `claude` escrito a mano dentro: tampoco mientras Claude está abierto.
- [ ] Icono de Claude en la barra lateral: una sesión de Claude Code lleva el logo de Claude (cuadrado terracota con el asterisco blanco) a la izquierda del título mientras Claude está abierto. Al salir de Claude (`/exit`) se pone gris; al volver a abrirlo, recupera el color. En una terminal el símbolo `terminal` pasa a ser el logo al escribir `claude` a mano y vuelve al salir de él. Nítido en pantalla Retina y en modo claro y oscuro.
- [ ] `ssh` a otra máquina desde una terminal y `cd` allí: la fila no cambia.
- [ ] Dos terminales en la misma carpeta (`X` y `X · 2`): al hacer `cd` en una, la otra pasa a llamarse `X`.
- [ ] Sesión de terminal: a la derecha de la barra de arriba sale la ruta de su carpeta. «Entrar en…» y los trozos escriben `cd '<carpeta>'` + ↵ en la terminal; la ruta y la fila de la barra lateral se ponen al día. Con algo escrito a medias, se borra antes. «Otra carpeta…» abre el Finder en su carpeta y hace el `cd` a la elegida.
- [ ] Ruta de la terminal con `vim` o `sleep 30` delante: sale atenuada, dice «La terminal está ocupada» y no escribe nada; al salir de vim vuelve a responder. Las sesiones de Claude no llevan ruta.
- [ ] Ruta de la terminal en una ventana estrecha: no tapa el nombre, la rama ni los botones de la derecha.
- [ ] Un `zsh -i -c 'pwd' > f` en una terminal de Taller: `f` no lleva caracteres raros (el aviso de carpeta solo sale a una terminal).
- [ ] Con la sección de proyectos plegada o desplegada, ⌘1…⌘9, ⌘K, ⌘N y arrastrar filas de sesiones funcionan como antes.
- [ ] ⌘N sobre una carpeta que ya tiene sesión: abre otra y la barra lateral muestra `Nombre · 2`.
- [ ] ⌘1…⌘9 cambian de sesión; el número sale solo al pasar el ratón por la fila.
- [ ] Arrastrar una fila reordena la lista y los atajos.
- [ ] ⌘W con Claude Code trabajando pide confirmación; parada, cierra sin preguntar.
- [ ] Salir y reabrir Taller: cada sesión retoma su conversación.
- [ ] Una sesión cuya carpeta ya no existe lo explica en vez de abrir una terminal.

## Estado en vivo, avisos y Dock

- [ ] Cuando Claude Code pide permiso o termina, la sesión pasa a "Necesitan tu atención".
- [ ] Con Taller en segundo plano llega la notificación; un clic en ella abre esa sesión.
- [ ] Pedir a Claude Code dos o tres subagentes en segundo plano que acaben a destiempo: con Taller en segundo plano llega un solo "Ha terminado", cuando el principal recoge el último; ninguno por cada subagente.
- [ ] ⌘⇧A salta a la siguiente sesión que espera y da la vuelta al final.
- [ ] El icono del Dock muestra cuántas sesiones esperan y se vacía al atenderlas.
- [ ] `/compact` en una sesión: la fila dice "Compactando" y, al acabar, vuelve a parada con el % de contexto ya bajado.
- [ ] Un error de la API (p. ej. sin red al enviar un prompt) lleva la sesión a "Necesitan tu atención" con el motivo.
- [ ] Clic derecho › *Renombrar…*: el nombre nuevo sale en la fila, la barra superior, ⌘K, la barra de menús y los avisos; la ayuda de la fila dice la carpeta.
- [ ] Renombrar una de dos sesiones de la misma carpeta: la otra pierde el `· 2`. Vaciar el nombre lo devuelve.
- [ ] El nombre se conserva al cerrar y reabrir Taller.

## Barra de menús

- [ ] El icono de terminal sale en la barra de menús; con una sesión esperando se rellena y muestra el número.
- [ ] El menú lista las sesiones (las que esperan primero) con su actividad; elegir una con Taller cerrada o detrás trae la ventana y va a esa sesión.
- [ ] *Nueva sesión…* abre el buscador de ⌘N; *Estadísticas…* trae Taller delante con las estadísticas; *Salir de Taller* sale como ⌘Q.
- [ ] Ajustes › *Mostrar icono en la barra de menús* lo quita y lo vuelve a poner al momento.

## Terminal

- [ ] ⌘F busca en el scrollback: ↵ y ⌘G más arriba, ⇧↵ y ⌘⇧G más abajo, esc cierra.
- [ ] Con el teclado en la shell de ⌘J, ⌘F busca en ella (la barra sale sobre la shell) y esc le devuelve el teclado; un clic en la otra terminal con la barra abierta pasa la búsqueda a esa y quita el resaltado de la anterior.
- [ ] ⌘+ ⌘− ⌘0 cambian el tamaño del texto en todas las terminales, también en una shell de ⌘J ya abierta.
- [ ] "Usar ⌥ como Meta" (Ajustes) se aplica sin reabrir, también en una shell de ⌘J ya abierta.
- [ ] Con más de 500 líneas de salida (`seq 1 3000` en la shell de ⌘J) se puede subir hasta la primera y ⌘F la encuentra.
- [ ] Ajustes › *Historial de la terminal* se aplica sin reabrir; al bajarlo a 1.000 se pierden las más antiguas.
- [ ] ⌘D divide la pantalla; ⌘[ ⌘] y ⌘⌥← ⌘⌥→ cambian de panel.
- [ ] ⌘J abre una shell debajo de Claude Code en la carpeta de la sesión.
- [ ] `echo $TERM_PROGRAM` en la shell de ⌘J imprime `Taller`, también si la app se lanzó desde Xcode o desde otra terminal (`ITERM_SESSION_ID`, `KITTY_WINDOW_ID`, `TMUX`… salen vacías).
- [ ] Un clic en cada terminal le da el teclado.
- [ ] Ocultar la shell con ⌘J no la cierra (al volver sigue su scrollback); `exit` sí la cierra.
- [ ] ⌘clic en una ruta relativa que cita Claude Code (`Taller/TallerApp.swift`): con ⌘ se subraya y sale la mano; el clic la abre en el editor por defecto. En una sesión de worktree, abre el fichero del worktree.
- [ ] ⌘clic en una ruta con línea (`Taller/TallerApp.swift:20` y `:20:5`): se abre en esa línea con VS Code, Cursor, Zed, Xcode o un IDE de JetBrains como editor por defecto de ese tipo (probar los que haya instalados; VS Code y Cursor pueden pedir confirmación la primera vez); con otro editor (TextEdit) se abre sin la línea.
- [ ] ⌘clic en una ruta con puntuación detrás (`…/TallerApp.swift:20.` al final de una frase) y en una de `git diff` (`b/Taller/TallerApp.swift`) abre el fichero.
- [ ] ⌘clic en una ruta que no existe (`Taller/NoExiste.swift:3`): no sale la mano (aunque se subraye) y el clic no hace nada (ni alerta).
- [ ] ⌘clic en un ejecutable (`scripts/` + un script con permiso de ejecución), en un `.command`, en un `.app` y en una carpeta: se señala en Finder, no se ejecuta ni se abre.
- [ ] ⌘clic en una URL `https://…` la abre en el navegador; en una con otro esquema (`ssh://host`) pide confirmación.
- [ ] En la shell de ⌘J: `ls Taller/*.swift` y `git status` dan rutas que se abren con ⌘clic; `grep -n` da `ruta:línea:` y abre en la línea. Tras `cd` a una subcarpeta, las rutas relativas a ella solo se abren si la shell anuncia su carpeta (OSC 7; zsh no lo hace por defecto en Taller); las relativas a la carpeta de la sesión siguen abriéndose.
- [ ] Con Claude Code en pantalla completa (`/tui fullscreen`, que captura el ratón): ⌘clic en una ruta la abre una sola vez (la abre Taller; Claude Code no la abre también en Finder) y no deja a Claude Code con una selección a medias.

## Prompts rápidos

- [ ] ⌘K con Claude Code abierto ofrece `/compact`, `/clear`, `/cost` y los prompts de Ajustes; elegir uno lo envía.
- [ ] Con Claude Code cerrado no se ofrecen.
- [ ] Con Claude trabajando, abrir ⌘K y bajar hasta un prompt propio; al acabar el turno aparecen `/compact`, `/clear`, `/cost` por delante, el resaltado sigue en el mismo prompt y ↵ envía ese.

## Worktrees

- [ ] Clic derecho › *Nueva sesión en un worktree…* con `feat/x`: crea `Repo-feat-x` y abre una sesión con los mismos argumentos.
- [ ] *Nueva sesión en un worktree…* con una rama que solo está en el remoto (`origin/feat/y`, sin rama local): el worktree tiene sus commits y la rama sigue a `origin/feat/y`.
- [ ] *Cerrar y eliminar worktree…* con cambios sin commitear: se niega y la sesión sigue abierta.
- [ ] Con solo ficheros nuevos sin `git add`: se niega igual, dice cuántos hay y la sesión sigue abierta.
- [ ] Sin cambios: cierra la sesión, quita la carpeta y la rama se conserva.

## Git

- [ ] Editar un fichero hace aparecer `●` junto a la rama.
- [ ] Un commit sin subir muestra `↑1`.

## Retomar conversaciones

- [ ] ⌘⇧R (o ⌘K › Retomar conversación, o clic derecho en una sesión) abre la lista de conversaciones de esa carpeta, la más reciente primero, con título, último prompt y fecha.
- [ ] Elegir una (↵ o doble clic) abre una sesión nueva `Repo · N` que retoma esa conversación.
- [ ] Una conversación ya abierta sale marcada "abierta" y el botón dice "Ir a la sesión": lleva a esa sesión sin abrir otra.
- [ ] Una carpeta sin conversaciones guardadas lo dice.
- [ ] Al cerrar y reabrir Taller, la sesión retomada sigue con su conversación.

## Panel de cambios

- [ ] ⌘⇧D (o clic en `+N −M · K ficheros`) abre el panel a la derecha; la terminal se estrecha y sigue teniendo el teclado.
- [ ] La lista muestra M / A / D / ? con sus `+/−`; un clic enseña el diff, con añadidas en verde y quitadas en rojo.
- [ ] Cuando Claude edita un fichero, el panel se actualiza solo (o con ↻).
- [ ] Al cambiar de sesión (⌘1…⌘9 o de panel en pantalla dividida) el panel pasa a la nueva.
- [ ] Doble clic (o clic derecho › Abrir) abre en su editor un fichero de texto o de código (`.swift`, `.md`, `.json`); clic derecho › Mostrar en Finder lo señala.
- [ ] Doble clic en un `setup.command`, un `.sh`, un `.app`, un `.html` o un `.txt` con permiso de ejecución (`chmod +x`) NO lo ejecuta ni lo abre: lo señala en Finder.
- [ ] Un enlace simbólico nuevo (`ln -s /etc/hosts enlace`) enseña "Enlace simbólico; su destino:" y la ruta, no el contenido del destino; doble clic lo señala en Finder.
- [ ] Un FIFO nuevo (`mkfifo tubo`), si aparece en la lista, dice que no es un fichero y el panel no se queda en "Leyendo diff…".
- [ ] Tras un "No se pudo leer el diff", elegir otro fichero quita el mensaje (se ve "Leyendo diff…" o el diff nuevo).
- [ ] Una carpeta que no es repo dice "La carpeta no es un repositorio git"; sin cambios, "Sin cambios respecto a HEAD".
- [ ] Un fichero binario dice "Fichero binario"; uno enorme se corta con aviso.

## Contexto y tokens

- [ ] La barra superior muestra el % de contexto: amarillo desde el 50 %, naranja desde el 70 %, rojo desde el 85 %.
- [ ] El % de la fila y de la barra superior coincide con el «% context» de tu statusline (también con `"autoCompactWindow": "auto"`), y la ayuda dice «según Claude Code».
- [ ] La statusline de Claude Code se ve igual que fuera de Taller (con la del usuario, la de un proyecto con `.claude/settings.json` propio, y sin ninguna: no sale nada).
- [ ] Tras `/clear` el % vuelve a empezar; tras `/compact` baja.
- [ ] Una sesión abierta antes de actualizar sigue con el % calculado hasta que se reabre.
- [ ] La ayuda del % da el desglose de entrada, salida y caché.
- [ ] Desde el 70 % el chip de la barra superior abre un menú con *Compactar*; al elegirlo se escribe `/compact` en Claude Code.
- [ ] Desde el 85 % el menú añade *Guardar un handoff* (si existe la skill) y *Empezar conversación nueva*, que pide confirmación antes de enviar `/clear`.
- [ ] Con Claude Code cerrado el chip no es un menú.
- [ ] Mientras Claude trabaja o pide permiso, el menú dice "Disponible cuando Claude termine" y sus entradas están deshabilitadas.
- [ ] Con un permiso a la vista, ⌘K no ofrece prompts (el ↵ aprobaría el permiso).
- [ ] Abrir la confirmación de `/clear`, cambiar a otra sesión con ⌘2 y confirmar: el `/clear` va a la sesión del diálogo, no a la nueva.
- [ ] Una sesión con título automático (`ai-title`) lo muestra en la fila en vez del último prompt.

## Tema de la sesión y uso del día

- [ ] Al enviar un prompt, la fila muestra debajo del nombre ese prompt; cuando Claude Code pone título a la conversación, sale el título.
- [ ] La ayuda de la fila muestra el título y el último prompt completos.
- [ ] Tras `/clear` el tema desaparece hasta el siguiente prompt.
- [ ] El pie muestra `Hoy N` y su ayuda el desglose y los proyectos; sube al terminar cada respuesta.

## Estadísticas

- [ ] Clic en `Hoy N`, Ver › *Estadísticas* (⌘⇧U), ⌘K › *Estadísticas* y la barra de menús › *Estadísticas…* las muestran en la ventana principal, en lugar de las terminales (no abren otra ventana). La barra lateral sigue ahí.
- [ ] Vuelven a las sesiones: la ✕, Esc, ⌘⇧U otra vez, clic en `Hoy N` otra vez, elegir una sesión en la barra lateral, ⌘1…⌘9 o ⌘N. Al volver, Claude Code sigue igual (no se ha redimensionado ni perdido texto) y tiene el teclado.
- [ ] Con las estadísticas delante, escribir no llega a ninguna terminal y un clic en la zona no da foco a un panel de debajo.
- [ ] La primera vez sale "Leyendo los transcripts de Claude Code…" y la interfaz de Taller sigue respondiendo mientras tanto; luego aparecen las cifras.
- [ ] Tras eso existe `~/Library/Application Support/Taller/usage-stats-cache.plist` (permisos `-rw-------`). Salir, reabrir Taller y abrir Estadísticas: las cifras salen al momento y cuadran con las de antes más lo nuevo.
- [ ] Borrar esa caché con Taller cerrada: al reabrir, Estadísticas vuelve a leerlo todo y enseña las mismas cifras.
- [ ] Hoy / 7 días / 30 días / Año cambian las seis cifras, las barras (24 por hora, 7 o 30 por día, 12 por mes) y las tarjetas de proyecto, modelo y herramientas; el heatmap anual y "Cuándo trabajas" no cambian.
- [ ] `Tokens nuevos` de Hoy coincide con `Hoy N` de la barra lateral; el % frente al periodo anterior sale verde si sube y rojo si baja.
- [ ] Pasar el ratón por un día del heatmap, una celda de "Cuándo trabajas" o una barra enseña el día o la hora y los tokens o prompts.
- [ ] El heatmap acaba en la semana actual, con los días que aún no han llegado vacíos; las rachas y el día récord cuadran con lo que se ve.
- [ ] Con Claude Code trabajando en una sesión, el bloque de 5 h muestra desde cuándo y cuánto falta; las cifras se actualizan solas cada minuto (o con el botón de actualizar).
- [ ] Doble clic (o clic derecho › *Retomar en una sesión*) en una fila de "Conversaciones más grandes" la abre en una sesión de Taller y vuelve a las sesiones; si ya estaba abierta, va a esa sesión.
- [ ] Con apariencia Clara se lee bien (heatmaps, barras y colores del contexto).
- [ ] Nada en `~/.claude` cambia al abrir las estadísticas (fecha de modificación de los transcripts) y no hay tráfico de red.

## Música (Spotify y Apple Music)

- [ ] Con Spotify y Música cerrados no hay tarjeta en la barra lateral.
- [ ] Con la app abierta y sin permiso sale la invitación; "Conectar con Spotify" o "Conectar con Apple Music" muestra el aviso de Automatización de macOS.
- [ ] La ✕ de la invitación la quita y no vuelve al reabrir Taller ni la app de música.
- [ ] Ajustes › Música: «Ninguno» quita la tarjeta al momento; cada servicio muestra su estado y permite conectar.
- [ ] Apple Music: canción, portada (si la pista la tiene), progreso y botones funcionan.
- [ ] Con los dos conectados, la tarjeta muestra el que suena; si suenan ambos, el último que empezó.
- [ ] Por defecto el reproductor es una fila de ~32 pt, sin borde y con el fondo del disco más tenue: icono de barras (sonando) o pausa, "título — artista" en una línea con corte, ⏯ y ⏭.
- [ ] Clic en la fila (fuera de los botones) la despliega a la tarjeta con portada y barra de progreso; el chevron de arriba a la derecha la pliega. Se conserva al reabrir Taller (por defecto, plegada).
- [ ] En la tarjeta desplegada los botones reproducen, pausan y cambian de canción; ⏯ y ⏭ de la fila plegada hacen lo mismo.
- [ ] La invitación a conectar y "Nada sonando" salen en la tarjeta de siempre, sin plegar.
- [ ] Un clic en la fila plegada, en la tarjeta o en ⏯ y ⏭ no quita el foco a la terminal: se sigue escribiendo en ella sin volver a hacer clic.
- [ ] Con *Reducir movimiento* el plegado y el desplegado no se animan; si no, duran 0,2 s.
- [ ] Cerrar Spotify o Música no los vuelve a abrir.

## Ajustes y apariencia

- [ ] Apariencia oscura, clara y del sistema cambian al momento.
- [ ] Clic derecho › *Argumentos de Claude Code…* (p. ej. `--model opus`) se aplica la próxima vez que se abre Claude Code.
- [ ] Ajustes › Mostrar en Finder abre la carpeta de `taller.log`.

## Barra lateral (v1.9)

Plegado y ancho

- [ ] Con una sesión trabajando (Claude Code escribiendo), arrastrar el borde de la barra lateral: la terminal se redibuja una sola vez al soltar, sin parpadear ni reflujar el texto mientras se arrastra.
- [ ] Plegar y desplegar con ⌃⌘S (y desde el menú) con una sesión trabajando: la animación es fluida y la terminal queda bien dibujada, sin líneas rotas ni tamaño erróneo.
- [ ] Doble clic en el borde vuelve al ancho por defecto; ⌃⌘S sobre una barra ya plegada la despliega con el ancho que tenía.
- [ ] El borde de 6 pt admite a la vez el arrastre y el doble clic: arrastrar no dispara el doble clic y un doble clic rápido no mueve el ancho.
- [ ] El ancho elegido y el estado plegado se conservan al cerrar y volver a abrir Taller.
- [ ] Con la barra plegada y sin ninguna sesión abierta, el botón de la barra lateral (`sidebar.left`) sigue en la barra superior y la despliega.

Proyectos en la barra

- [ ] Las sesiones salen agrupadas bajo la cabecera de su proyecto (nombre de la carpeta principal del repo); dos worktrees del mismo repo y la misma carpeta abierta dos veces caen en el mismo proyecto. Sin git, el proyecto es la carpeta.
- [ ] Un worktree nuevo (desde la cabecera, la paleta o una sesión) sale directamente bajo su repo, sin saltar de sitio después.
- [ ] Tras actualizar desde una versión anterior, la barra se pinta ya agrupada y los proyectos que tenían una sesión fijada quedan fijados; el color elegido en una sesión pasa a su proyecto.
- [ ] Cabecera: triángulo, avatar con el color del proyecto, nombre, nº de sesiones y `+` al pasar el ratón; el `+` ofrece *Nueva sesión de Claude Code*, *Nueva terminal* y *Nuevo worktree…* (solo en repos), en la carpeta principal.
- [ ] Clic derecho en la cabecera: *Fijar proyecto* / *Dejar de fijar*, *Color*, *Plegar* / *Desplegar*, *Abrir en Finder* y *Cerrar todas las sesiones…* (con confirmación si alguna trabaja).
- [ ] Fijar un proyecto lo sube al principio y pone un `pin.fill` gris en su cabecera; no hay sección *Fijadas*. El menú *Sesión* ofrece *Fijar proyecto* sobre el proyecto de la sesión seleccionada.
- [ ] Color de proyecto: se ve en el avatar de la cabecera, la barra de herramientas de la sesión y la cabecera del panel secundario; quitarlo vuelve al color por nombre; se conserva al reabrir.
- [ ] Plegar (triángulo o clic en la cabecera): el proyecto enseña su nº de sesiones y un punto con el color del peor estado (espera > trabajando > terminado > sin arrancar); lo plegado se conserva al reabrir.
- [ ] Plegar un proyecto con la sesión seleccionada dentro: la terminal sigue igual y la cabecera se pinta como seleccionada; en el panel derecho de la pantalla dividida, con el fondo más tenue.
- [ ] Ir a una sesión oculta (⌘K, aviso, menú de la barra de menús o ⌘⇧A) despliega su proyecto y la deja seleccionada a la vista.
- [ ] ⌘1…⌘9 siguen el orden visible: proyectos fijados primero y luego el resto, y las sesiones de cada uno en orden. Las sesiones de un proyecto plegado que no esperan no llevan número.
- [ ] Una sesión que entra en *Necesitan tu atención* y vuelve a salir no cambia en ningún momento los números ⌘1…⌘9 de las demás.
- [ ] Un proyecto con todas sus sesiones esperando conserva su cabecera (con número y punto naranja) sin filas debajo; al salir de la espera nada se mueve.
- [ ] Cerrar la última sesión de un proyecto quita su cabecera.
- [ ] *Necesitan tu atención*: las filas llevan "Proyecto · rama", una barra naranja de 2 pt a la izquierda del grupo y conservan su número; el orden de ⌘K, la barra de menús y ⌘⇧A coincide con el de la barra.
- [ ] *Abrir proyecto* (antes *Carpetas*) sale plegada por defecto y el punto azul de "abierta" se mantiene.
- [ ] Etiquetas de grupo en mayúsculas pequeñas grises; 10 pt de aire entre proyectos y 2 pt entre sesiones.

Fila de sesión

- [ ] Sin avatar y con sangría bajo la cabecera, alineada con el nombre del proyecto.
- [ ] Icono a la izquierda, de 16 pt: el logo de Claude con Claude Code abierto, con el anillo giratorio del acento alrededor si trabaja (quieto con *Reducir movimiento*) y el punto amarillo que respira en la esquina si espera; sin nada más si ha terminado (no hay ✓). Sin abrir o con Claude cerrado, el logo en gris. Icono `terminal` en las terminales. Nada más arrancar Claude no sale amarillo.
- [ ] Línea 1: la rama (repo), el nombre propio si se renombró o la carpeta (sin git); con la misma rama dos veces sale "· 2" en la segunda. ⌘N al pasar el ratón y ⚠ si hay choques; sin ● ni ↑↓ de git (están en la barra de arriba).
- [ ] Línea 2: la actividad del hook y el tiempo si trabaja ("Editando LoginView.swift · 0:42"), el mensaje en amarillo si espera, el tema o "Lista" si terminó (sin "hace N min") y "Terminal" en las terminales; una línea con corte.
- [ ] Barra de contexto de 2 pt al pie y el número en mono a la derecha de la línea 2, siempre que haya dato; el color cambia con el nivel.
- [ ] La barra de permiso (Permitir/Denegar) sigue debajo de la fila.
- [ ] Selección: fondo con el acento al ~18 % y nombre en semibold; la del panel derecho de la pantalla dividida al ~8 %. Sin bordes, y el acento solo en la barra lateral.
- [ ] El menú contextual de la fila no tiene *Color* ni *Plegar grupo* y sí *Fijar proyecto* / *Dejar de fijar*.

Arrastrar proyectos y sesiones

- [ ] Arrastrar una cabecera sobre otra del mismo bloque (fijados / resto) reordena proyectos con todas sus sesiones; entre bloques, no cambia nada.
- [ ] Arrastrar una sesión sobre otra del mismo proyecto la reordena; sobre otro proyecto no se puede (sin línea de inserción) y los números ⌘1…⌘9 no cambian.
- [ ] Al reordenar aparece una línea de inserción (con un punto al inicio) en el hueco exacto donde caerá la sesión: encima de la fila destino si sube, debajo si baja. Comprobarlo subiendo y bajando.
- [ ] Sobre un destino no válido (otro proyecto o la misma fila) no hay línea.
- [ ] La fila arrastrada queda atenuada mientras dura el arrastre.
- [ ] Al soltar, el cambio de orden se anima (unos 0,2 s).
- [ ] Si durante el arrastre una sesión pasa a esperar, la línea puede quedarse donde estaba hasta mover el cursor a otra fila (comportamiento conocido).
- [ ] Con dos o más sesiones, al empezar a arrastrar una sesión aparece sobre la zona de terminales la capa con las mitades *Izquierda* y *Derecha*; la mitad bajo el cursor se resalta con el avatar, el nombre y "Soltar a la izquierda" / "Soltar a la derecha", y la otra queda tenue.
- [ ] Con una sola sesión abierta no aparece la capa.
- [ ] Sin pantalla dividida, soltar otra sesión en una mitad: divide; la soltada ocupa esa mitad y la que se veía pasa a la otra.
- [ ] Sin pantalla dividida, soltar la sesión que ya se ve: ocupa esa mitad y la otra es la primera en espera o, si no hay, la siguiente.
- [ ] Con pantalla dividida, soltar otra sesión en una mitad: sustituye a la de esa mitad.
- [ ] Con pantalla dividida, soltar en una mitad la sesión que está en la otra: se intercambian.
- [ ] Con pantalla dividida, soltar en una mitad la sesión que ya está en ella: no cambia nada.
- [ ] Tras soltar, el foco del teclado queda en la mitad donde se soltó.
- [ ] Arrastrar una sesión desde *Necesitan tu atención* al centro la divide igual; reordenar desde ahí sigue sin ser posible.
- [ ] Con Estadísticas abiertas, soltar en una mitad cierra Estadísticas y deja la pantalla dividida.
- [ ] Con el panel de cambios superpuesto (ventana estrecha), la capa de dividir lo cubre y se puede soltar en la mitad derecha.
- [ ] Después de arrastrar sesiones, arrastrar un fichero de Finder o una imagen a la terminal sigue pegando su ruta como antes (la capa no aparece ni interfiere).

Pantalla dividida

- [ ] Al pasar el ratón por la cabecera de cada panel aparece una × con la ayuda "Quitar de la pantalla dividida".
- [ ] × en el panel izquierdo: el derecho queda a pantalla completa, seleccionado y con el foco.
- [ ] × en el panel derecho: el izquierdo queda a pantalla completa, seleccionado y con el foco.
- [ ] Quitar un panel no cierra su sesión: sigue en la barra lateral y se puede volver a abrir.
- [ ] Arrastrar la línea entre paneles mueve solo la línea (resaltada con el color de acento); los paneles cambian de ancho al soltar y las terminales no se redimensionan a mitad del arrastre.
- [ ] Ningún panel baja de 320 pt; en una ventana tan estrecha que no caben dos, quedan al 50/50.
- [ ] Doble clic en la línea vuelve a 50/50.
- [ ] El ancho elegido se conserva al cerrar y volver a abrir Taller.
- [ ] Con VoiceOver, la cabecera de cada panel ofrece la acción "Quitar de la pantalla dividida".

Color

- [ ] Clic derecho › *Color*: las muestras del submenú se ven en color, no en monocromo (plantilla del sistema).
- [ ] El color elegido se ve en los tres sitios: fila de la barra lateral, barra de herramientas de la sesión y cabecera del panel secundario (split).
- [ ] Quitar el color deja los tres sitios con el aspecto normal; el color se conserva tras reabrir Taller.

Atajos y pantalla vacía

- [ ] ⌘/ abre la hoja de atajos con todos los atajos agrupados y se cierra con Esc o al volver a pulsar ⌘/.
- [ ] ⌘/ (⇧⌘7 en teclado español) abre la hoja de atajos.
- [ ] ⌘K › *Atajos de teclado* abre la misma hoja; en la pantalla vacía, el enlace *Ver atajos ⌘/* también.
- [ ] Sin ninguna sesión y sin carpetas recientes, la pantalla vacía muestra solo la invitación a abrir una carpeta, sin lista.
- [ ] Sin ninguna sesión y con carpetas recientes, la pantalla vacía las lista; un clic en una abre sesión en esa carpeta.

## Sesiones de terminal

Paleta (⌘N)

- [ ] La paleta de nueva sesión muestra arriba el selector *Claude Code | Terminal*, y cada vez que se abre empieza en *Claude Code*.
- [ ] Con *Terminal* elegido, el pie de la paleta dice "↵ Abrir terminal"; con *Claude Code*, "↵ Abrir con Claude".
- [ ] Hacer clic en el selector no quita el foco al campo de búsqueda: sigue filtrando al escribir y las flechas y ↵ siguen funcionando.
- [ ] Con *Terminal* elegido, una carpeta de la lista, *Otra carpeta…* y la opción worktree (⌘↵) abren una terminal, no Claude Code.
- [ ] La hoja del worktree dice "una terminal" cuando se ha elegido *Terminal*.
- [ ] Tras cerrar la paleta, la siguiente vez vuelve a *Claude Code*, también si se abrió desde *Nueva terminal…*.

Otros accesos

- [ ] La pantalla vacía ofrece *Nueva sesión de Claude…* y *Nueva terminal…*; el segundo abre la paleta ya en *Terminal*.
- [ ] ⌘K › *Nueva terminal…* abre la paleta en *Terminal*.
- [ ] Clic derecho en cualquier sesión › *Abrir terminal aquí* abre una terminal en su carpeta.
- [ ] Desde una sesión en un worktree, *Abrir terminal aquí* abre la terminal en la carpeta del worktree, no en la del repo principal.
- [ ] La terminal abierta así sale en el mismo proyecto que la sesión de origen.

Aspecto

- [ ] Una sesión de terminal muestra el símbolo `terminal` (no el avatar de Claude) en la fila de la barra lateral, la barra superior, la cabecera del panel, la capa de soltar para dividir y ⌘K.
- [ ] El símbolo toma el color de la sesión; cambiar o quitar el color lo actualiza en esos cinco sitios.
- [ ] La etiqueta de estado de la terminal es "Terminal".

Sin funciones de Claude Code

- [ ] En una terminal no aparecen *Conversaciones*, *Argumentos de Claude Code…*, *Abrir Claude Code*, retomar, prompts rápidos ni órdenes rápidas.
- [ ] Una terminal nunca entra en *Necesitan tu atención*, ni siquiera tras pulsar teclas o con salida en pantalla.
- [ ] ⌘⇧A y la insignia del Dock no cuentan las terminales, tampoco tras pulsar teclas en ellas.

Reabrir

- [ ] Cerrar y volver a abrir Taller con una terminal abierta la reabre como shell (nunca `claude --continue`) en su carpeta.
- [ ] Tras escribir `exit`, *Reabrir* vuelve a abrir el shell.
- [ ] Una sesión de Claude Code en la misma carpeta que una terminal conserva su `--continue` al reabrir Taller.

Como las demás sesiones

- [ ] Una terminal se puede fijar, cambiar de color, arrastrar para reordenar y soltar en una mitad para dividir la pantalla.
- [ ] En pantalla dividida, cada panel de terminal tiene su × y la línea divisoria funciona igual.
- [ ] Un `sessions.json` anterior a esta versión carga y todas sus sesiones se abren como Claude Code.

## Actualizaciones

- [ ] Ajustes muestra la versión instalada (`Versión 1.8 (8)`).
- [ ] *Taller › Buscar actualizaciones…* responde: o "estás al día" o el aviso con las novedades, en español.
- [ ] El aviso no ofrece instalar automáticamente las siguientes versiones.
- [ ] Ajustes › *Buscar actualizaciones automáticamente* se conserva al reabrir.
- [ ] Con sesiones activas, *Instalar y volver a abrir* pasa por el aviso de salida; si se cancela, Taller sigue abierta.
- [ ] Tras actualizar, Taller se reabre sola en la versión nueva y las sesiones se retoman.
- [ ] Sin red, *Buscar actualizaciones…* muestra un error y la app sigue funcionando.

## Aviso de choques

- [ ] Dos sesiones de Claude Code en la misma carpeta; que las dos editen el mismo fichero: las dos filas llevan el triángulo naranja y su ayuda dice el fichero y la otra sesión.
- [ ] Sale un aviso del sistema la primera vez, y no otra vez por más ediciones del mismo fichero.
- [ ] Clic en el aviso abre la sesión; clic derecho › *Ir a …* lleva a la otra.
- [ ] Commit del fichero (o descartarlo): tras el siguiente turno de Claude, el triángulo desaparece.
- [ ] `/clear` en una de las dos o cerrarla: el triángulo desaparece en la otra.
- [ ] Una sesión en un worktree del mismo repo editando el mismo fichero relativo no marca nada.
- [ ] Un fichero editado solo con `sed -i` desde `Bash` no marca nada (limitación conocida).
