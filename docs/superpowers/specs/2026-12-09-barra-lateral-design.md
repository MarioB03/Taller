# Barra lateral, atajos, pantalla vacía y color de sesión — diseño

Fecha: 2026-12-09 · Rama: `feat/barra-lateral` (desde `develop`) · El usuario eligió las cinco
mejoras y la forma de agrupar (anidar las repetidas); el resto son decisiones mías.

## Por qué

Con seis u ocho sesiones abiertas la barra lateral es una lista plana de ancho fijo: los worktrees
del mismo repo salen sueltos, no hay forma de dejar arriba las sesiones de siempre, la barra no se
puede esconder para dar sitio a las terminales y los ~25 atajos solo se descubren por casualidad.
Al arrancar sin sesiones, la pantalla vacía no ofrece nada salvo un botón.

Éxito: se ve de un vistazo qué sesiones son del mismo repo, las importantes están arriba, la barra
se esconde con un atajo, ⌘/ enseña todos los atajos y abrir el primer proyecto del día es un clic.

## Objetivos

1. **Barra lateral plegable y con ancho ajustable.**
2. **Hoja de atajos** (⌘/).
3. **Anidar las sesiones del mismo repo** y **fijar** sesiones arriba.
4. **Pantalla vacía** con las carpetas recientes.
5. **Color elegido** por sesión para el avatar.

## No objetivos

- Agrupar siempre por repo con cabeceras (opción A, descartada: con una sesión por repo, que es lo
  habitual, llena la lista de cabeceras de una fila).
- Interruptor de agrupar/no agrupar (opción C).
- Etiquetas de texto: el nombre propio (Renombrar…) ya cubre eso.
- Atajos configurables por el usuario.

## Anti-objetivos

- Que ⌘1…⌘9 dejen de coincidir con lo que se ve en la lista.
- Que plegar o redimensionar la barra cambie el tamaño de la PTY más de una vez por gesto (la
  terminal se redibuja en cada cambio de tamaño).
- Colores nuevos fuera de la paleta del avatar; cajas con borde (línea "nativa" de la v1.2).
- Red, cuentas o escribir fuera de `UserDefaults` y `sessions.json`.

## Restricciones

- macOS 14, SwiftUI, Swift 6. La lógica pura va a `TallerCore` con tests; la vista, en `Taller/UI`.
- `sessions.json` antiguos tienen que seguir cargando (`SessionRecord` decodifica con valores por
  defecto) y una versión anterior de Taller tiene que poder leer el nuevo (claves extra se ignoran).
- Sin nombres de Mercadona en código, tests ni docs.

## Enfoques considerados (punto 3)

- **A. Siempre por repo**, cabecera plegable por repo. Descartado (ver no objetivos).
- **B. Anidar solo las repetidas** — **elegida por el usuario**. Las sesiones de un mismo repo
  (worktrees o la misma carpeta abierta dos veces) cuelgan, con sangría, de la primera de ese repo;
  el resto sigue plana.
- **C. Interruptor** en el menú Visualización. Descartado: duplica el trabajo para poco.

## Diseño

### 1. Barra lateral plegable y redimensionable

- **Plegar**: Visualización › *Ocultar barra lateral* / *Mostrar barra lateral*, **⌃⌘S** (el atajo
  estándar de macOS). Además un botón `sidebar.left` en la barra superior, a la izquierda del
  nombre, siempre visible (con la barra plegada es la forma de volver a abrirla con el ratón).
- Plegada, la columna principal ocupa todo el ancho; la barra superior deja el hueco de los botones
  de la ventana (`Theme.trafficLightsHeight` ya existe para la barra; aquí es un margen izquierdo
  de ~78 pt) para que el nombre no quede debajo de ellos.
- Animación corta (0,2 s). Para no redimensionar la PTY en cada fotograma, durante la animación
  la terminal no recalcula filas/columnas: se ajusta una vez al terminar (ver *Lo que queda al
  constructor*).
- **Ancho**: se arrastra el borde derecho de la barra (cursor `resizeLeftRight`, zona de 6 pt).
  Mínimo 220 pt, máximo 420 pt, por defecto 272 pt (el actual). Doble clic en el borde vuelve a
  272. Igual que al plegar, la PTY se ajusta al soltar, no en cada movimiento.
- Ancho y estado plegado se guardan en `UserDefaults` (`sidebarWidth`, `sidebarCollapsed`) y se
  restauran al abrir.
- Con la barra plegada siguen avisando la insignia del Dock y el icono de la barra de menús; no
  se añade nada más.

### 2. Hoja de atajos (⌘/)

- Ayuda › *Atajos de teclado*, **⌘/**. Se abre como las paletas (`CommandPalette`): capa encima
  de la ventana con fondo oscurecido, se cierra con Esc o clic fuera. Sin buscador.
- Dos columnas, por grupos: **Sesiones** (⌘N, ⌘W, ⌘K, ⌘1…⌘9, ⌘⇧A, ⌘⇧R), **Ventana** (⌃⌘S,
  ⌘D, ⌘[ ⌘], ⌘⌥← ⌘⌥→, ⌘⇧D, ⌘J, ⌘⇧U), **Terminal** (⌘F, ⌘G, ⌘⇧G, ⌘+, ⌘−, ⌘0, ⌘-clic en una
  ruta, ⌘V con imagen), **Ayuda** (⌘/, ⌘,).
- La lista vive en un solo sitio (`TallerCore/KeyboardShortcuts.swift`, datos puros: grupo, título,
  teclas). Un test comprueba que no hay dos entradas con las mismas teclas; los menús siguen
  declarando sus atajos en `TallerApp.swift` (SwiftUI lo exige así).
- También una entrada *Atajos de teclado* en ⌘K, y un enlace "Ver atajos ⌘/" en la pantalla vacía.

### 3. Anidar las del mismo repo y fijar arriba

**Clave de repo.** `GitInfo` gana `commonDir: String?`: la ruta absoluta y resuelta de
`git rev-parse --git-common-dir`, que ya se pide para saber si es un worktree. Dos sesiones son del
mismo repo si tienen el mismo `commonDir`. Sin git (o mientras no ha llegado la primera
inspección), cada sesión es su propio grupo.

**Fijar.** `SessionRecord.pinned: Bool` (por defecto `false`). Menú contextual de la fila y menú
Sesión: *Fijar arriba* / *Dejar de fijar*. Las fijadas salen en un bloque **Fijadas** encima de
**Sesiones**; si no hay ninguna, el bloque no aparece.

**Orden visible** (lógica pura nueva, `SessionLayout.sidebarOrder`):

1. Se parte del orden del registro (el que cambia al arrastrar).
2. Se separan las fijadas del resto, conservando el orden.
3. Dentro de cada bloque, cada sesión cuyo repo ya apareció antes en ese bloque se coloca justo
   detrás de la primera de su repo (y de sus hermanas anteriores), con nivel de sangría 1.
4. El resultado es: fijadas (con anidado) + resto (con anidado).

Una fijada y una sin fijar del mismo repo no se anidan entre sí: cada una en su bloque.

**Atajos ⌘1…⌘9, ⌘⇧A y la sesión del panel secundario** siguen este orden (lo llamo *orden de la
barra*), no el del registro. El orden de la barra incluye las sesiones en espera en su sitio: así
los números no se corren cada vez que una sesión entra o sale de **Necesitan tu atención**. Ese
grupo sigue igual que hoy: las sesiones en espera se sacan arriba temporalmente, sin anidar,
conservan su número y dejan su hueco en **Fijadas**/**Sesiones**.

**Madre en espera.** Si la madre de un grupo pasa a **Necesitan tu atención**, en **Sesiones** la
primera hija que quede hace de cabeza solo para pintar (sin sangría, con el triángulo y el `+N`).
Los números, el registro y el arrastre no cambian: arrastrar esa cabeza provisional mueve el grupo
entero como si fuera la madre.

**De dónde sale `commonDir`.** Hoy git solo se inspecciona para la sesión seleccionada y la
secundaria. Para que el anidado esté desde el arranque, al cargar las sesiones (y al añadir una) se
lanza un `git rev-parse --git-common-dir` por sesión, en segundo plano y fuera del pool cooperativo
como `GitInspector.check`. No se guarda en `sessions.json`. Hasta que llega la respuesta, la sesión
va suelta (en la práctica, milisegundos al abrir).

**Hijas ocultas.** Las hijas de un grupo plegado no tienen número y no se eligen nunca para el panel
secundario. Ir a una hija oculta (⌘K, notificación, aviso de permiso, menú de la barra de menús,
⌘⇧A) despliega su grupo. Plegar un grupo con una hija seleccionada o en el panel secundario pasa la
selección a la madre (y la secundaria se recalcula como hoy).

**Fila hija.** Sangría de 18 pt; avatar de 18 pt en vez de 22. Como su nombre suele repetir el del
repo, la rama sube a la segunda línea (color `secondaryText`) y el tema pasa a la tercera; la altura
de la fila no cambia. El resto (estado, contexto, permiso pendiente) es igual.

**Plegar el grupo.** La fila madre de un grupo con hijas muestra a la izquierda un triángulo
(`chevron.right`/`chevron.down`) al pasar el ratón o si está plegado. Plegado, las hijas no se ven y
la madre muestra `+2`. Lo plegado se guarda por `commonDir` en `UserDefaults`. Las hijas plegadas
no cuentan para ⌘1…⌘9 (no se ven); una hija que pasa a esperar respuesta sale igualmente en
**Necesitan tu atención**.

**Arrastrar.**
- Arrastrar una madre mueve el grupo entero (madre e hijas) dentro de su bloque.
- Arrastrar una hija sobre otra fila del mismo grupo la reordena dentro del grupo (si acaba la
  primera del registro, pasa a ser la madre).
- Soltar una hija fuera de su grupo, o una sesión en el otro bloque, no hace nada (no hay forma de
  "sacar" una sesión de su repo; para eso no tendría sentido anidarla).
- Fijar/desfijar es solo por menú, no por arrastre.

### 4. Pantalla vacía

Sin sesiones abiertas, en el centro:

- Título "Ninguna sesión abierta".
- **Recientes**: hasta 6 de `model.recentPaths` que existan en disco, como filas planas (avatar,
  nombre de la carpeta, ruta con `~`). Clic abre una sesión ahí (mismo camino que elegirla en ⌘N).
- Botón **Nueva sesión… ⌘N** y enlace discreto **Ver atajos ⌘/**.
- Sin recientes, se queda como hoy (texto + botón) más el enlace de atajos.

### 5. Color de la sesión

- `SessionRecord.colorIndex: Int?` (0…5, índice en `Theme.avatarPalette`); `nil` = automático, el
  hash del nombre como hasta ahora.
- Menú contextual de la fila y menú Sesión: submenú **Color** con *Automático* y los seis tonos
  (cada uno con su muestra y un nombre: Azul, Verde, Ámbar, Rosa, Violeta, Turquesa — se ajustan a
  los tonos reales de la paleta), con marca en el actual.
- El color se ve en el avatar de la fila, en la cabecera de panel de la pantalla dividida (el
  `StatusDot` se queda; se añade el avatar pequeño de 14 pt delante del nombre) y en la barra
  superior (avatar de 16 pt delante del nombre).
- Se guarda por sesión, no por repo: dos worktrees del mismo repo pueden tener colores distintos.

## Persistencia

- `SessionRecord`: `pinned` y `colorIndex`, opcionales al decodificar (ficheros antiguos cargan).
- `UserDefaults`: `sidebarWidth`, `sidebarCollapsed`, grupos plegados por `commonDir`.

## Pruebas

- `TallerCore`: `sidebarOrder` (anidado, fijadas, grupos plegados, sin git), movimientos de
  arrastre de grupo e hija, decodificación de `SessionRecord` antiguo y nuevo, `commonDir` desde la
  salida de `rev-parse`, catálogo de atajos sin duplicados, ancho limitado a 220…420.
- A mano (se añade a `docs/checklist-manual.md`): plegar/desplegar y arrastrar el borde con una
  sesión trabajando (la terminal se redibuja bien), worktree que se anida bajo su repo, fijar y
  ⌘1…⌘9, color en los tres sitios, pantalla vacía con y sin recientes, ⌘/.

## Lo que queda al constructor

- Cómo congelar el tamaño de la PTY durante la animación y el arrastre (por ejemplo, un indicador
  en `WindowState` que `TerminalHostView` mire antes de propagar el `setFrameSize`).
- La forma exacta del área de arrastre del borde y del triángulo de plegar, siguiendo `Theme`.
- El orden de commits: un commit por punto, empezando por la lógica de `TallerCore` con sus tests.
