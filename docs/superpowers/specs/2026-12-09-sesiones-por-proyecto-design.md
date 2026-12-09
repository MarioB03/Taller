# Sesiones por proyecto y barra lateral más legible — diseño

Fecha: 2026-12-09 · Rama propuesta: `feat/sesiones-por-proyecto` (desde `develop`).
El usuario eligió agrupar por proyecto (opción A) y todos los extras propuestos; el detalle visual
lo dejó a mi criterio ("lo que se te ocurra"). Lo marcado *(mi decisión)* es mío.

## Por qué

El usuario ve la barra lateral "feísima" y poco útil. Con la captura delante:

- El bloque **Sesiones** pesa lo mismo que el árbol de `~/Desarrollo` que tiene debajo; lo abierto y
  lo que es solo una carpeta se distinguen por un punto azul.
- La fila dice poco: nombre, rama y "Terminó hace 5 min" en gris. El % de contexto solo sale por
  encima del 50 %, lo que está haciendo Claude es un texto gris más y el último prompt vive en el
  tooltip.
- Los avatares (cuadrados oscuros con dos letras) se parecen todos y no ayudan a reconocer nada.
- El reproductor ocupa un tercio de la barra.
- La selección apenas se nota.

Éxito: al mirar la barra se ve qué proyectos están abiertos, qué hace cada sesión y cuál necesita
al usuario, sin leer letra gris; la música no le quita sitio a las sesiones.

## Objetivos

1. **Secciones por proyecto**: cada proyecto con sesiones abiertas tiene su cabecera y sus sesiones
   debajo. Sustituye al anidado actual (madre/hijas con triángulo y línea guía).
2. **Fijar proyecto** en lugar de fijar sesión.
3. **Filas más vivas**: qué está haciendo ahora / último tema, y contexto siempre visible.
4. **Estado legible por color**, sin avatar por sesión.
5. **Selección más marcada** y cabeceras con jerarquía.
6. **Reproductor compacto** de una línea por defecto, desplegable.
7. El árbol de carpetas pasa a llamarse **Abrir proyecto**, plegado al final.

## No objetivos

- Unificar sesiones y árbol en una sola lista (opción B, descartada: las carpetas que no son repo
  complican la lista y lo abierto se mezcla con lo que no).
- Selector o filtro por proyecto (opción C, descartada: esconde el estado de los demás).
- Cambiar ⌘K, la paleta de nueva sesión, el panel de cambios o la terminal.
- Mover sesiones de un proyecto a otro arrastrando (el proyecto lo decide la carpeta).

## Anti-objetivos

- Que ⌘1…⌘9 dejen de coincidir con lo que se ve.
- Que una sesión salte de sección al arrancar Taller (llega `repoKey` tarde y se recoloca).
- Volver a cajas con borde o más colores fuera de la paleta (línea "nativa" de la v1.2).
- Red, cuentas o escribir fuera de `UserDefaults` y `sessions.json`.
- Que el reproductor compacto robe el foco a la terminal (hoy ningún control lo acepta; se
  mantiene).

## Restricciones

- macOS 14, SwiftUI, Swift 6. Lógica pura en `TallerCore` con tests; vistas en `Taller/UI`.
- `sessions.json` antiguos cargan (campos nuevos con valor por defecto) y una versión anterior de
  Taller lee el nuevo (claves extra se ignoran).
- Sin nombres de Mercadona en código, tests ni docs.

## Enfoques

- **A. Secciones por proyecto, solo con lo abierto** — **elegida**. Cabecera por proyecto con sus
  sesiones; "Necesitan tu atención" sigue arriba; el árbol queda al final como "Abrir proyecto".
  Mantiene ⌘1…⌘9, arrastrar y dividir casi como están.
- **B. Una sola lista de proyectos** (abiertos y el resto de `~/Desarrollo`). Descartada: ver no
  objetivos.
- **C. Selector de proyecto arriba**. Descartada: oculta el estado de los otros proyectos.

## Diseño

### Boceto

```
 Buscar                              ⌘K
 NECESITAN TU ATENCIÓN  1
 ┃ ● Taller · develop                   ← fila de sesión normal, en naranja
 ┃   Quiere ejecutar git push  [Permitir] [Denegar]

 ▾ [AC] ACTIVO2                      2  +    ← cabecera de proyecto
   ◐ feature/ACT2-37806                     ← trabajando (anillo animado)
     Editando LoginView.swift
     ▬▬▬▬▬▬▬▬▬▬▬▬▬▬▬▬▬▬▬▬░░░░░░░ 62 %          ← barra de contexto
   ✓ develop                         ⌘2
     Refactor del login · hace 5 min
 ▸ [TA] Taller   ●                     1  +  ← plegado: punto con el peor estado

 ▸ Abrir proyecto

 ▶ Perfect Daughter — The Warning   ⏯ ⏭    ← reproductor compacto
 + Nueva sesión            Hoy 12,2 M   ⚙
```

### 1. Qué es un proyecto

- **Clave de proyecto** = `repoKey` (`GitInfo.commonDir`) si la sesión está en un repo; si no, la
  ruta resuelta de su carpeta. Dos worktrees del mismo repo y la misma carpeta abierta dos veces
  caen en el mismo proyecto.
- **Nombre** = última componente de la carpeta principal del repo (la que contiene `commonDir`, o
  `commonDir` sin el `/.git` final); sin git, la de la carpeta. Si el usuario renombró una sesión,
  eso cambia el nombre de la sesión, no del proyecto *(mi decisión)*.
- **Sin saltos al arrancar**: `SessionRecord` gana `projectKey: String?` con la última clave
  conocida. Al cargar se usa esa; cuando llega la inspección y es distinta, se actualiza (y la
  sesión se mueve, pero solo pasa si el repo cambió de sitio) *(mi decisión)*.
- **Sesiones nuevas**: antes de añadirla a la barra se resuelve su clave con
  `GitInspector.repoIdentity` (una llamada a git, rápida); si tarda más de ~0,5 s se usa la ruta
  de la carpeta y se recoloca cuando llegue. Así un worktree nuevo sale directamente bajo su repo
  *(mi decisión)*.
- **Primera vez tras actualizar**: los registros sin `projectKey` se resuelven igual antes de pintar
  la barra, todos a la vez y con el mismo límite de ~0,5 s; los que no lleguen, por ruta y se
  recolocan *(mi decisión)*.

### 2. Orden y lógica (TallerCore)

`SidebarLayout` se rehace alrededor de proyectos. Lógica pura nueva, con tests:

- Entrada: sesiones en orden de registro con su `projectKey`, si su proyecto está fijado, y los
  proyectos plegados.
- **Orden de proyectos**: fijados primero, luego el resto; dentro de cada bloque, por la posición
  de su primera sesión en el registro (así el orden guardado sigue sirviendo).
- **Orden de sesiones** dentro del proyecto: el del registro.
- Salida: filas `.project(key)` y `.session(id)` con lo que la vista necesita (nombre, nº de
  sesiones, plegado, peor estado si está plegado).
- **⌘1…⌘9** numeran las sesiones en ese orden. Llevan número las que se ven: las de proyectos
  desplegados y las que esperan respuesta (aunque su proyecto esté plegado, porque se ven arriba),
  y estas conservan su número en su sitio del orden, como hoy. Las de un proyecto plegado que no
  esperan no llevan número *(mi decisión)*.
- **Proyecto con todas sus sesiones esperando**: la cabecera se sigue pintando (con su nº y el punto
  naranja), sin filas debajo; así no cambia el orden ni los números al entrar y salir de la espera
  *(mi decisión)*.
- Desaparecen `parentID` como criterio de anidado, `SidebarBlock.pinned/others` por sesión, los
  grupos madre/hijas y `GroupGuideLine`/`GroupDisclosure` de sesión. `parentID` se sigue guardando
  (no se borra del registro) pero la barra no lo usa.
- **Peor estado** de un proyecto, de más a menos urgente: espera respuesta > trabajando >
  terminado > sin arrancar / Claude cerrado. Cuentan todas sus sesiones, también las que se ven
  arriba en "Necesitan tu atención".

### 3. Fijar y plegar proyectos

- **Fijar**: `UserDefaults` `pinnedProjects: [String]` (claves de proyecto). Menú contextual de la
  cabecera y menú Sesión (*Fijar proyecto* / *Dejar de fijar*, sobre el proyecto de la sesión
  seleccionada).
- **Migración**: al cargar, un proyecto cuya sesión tenía `pinned = true` queda fijado; el campo
  `pinned` del registro (y `colorIndex`, ver §4) se deja de escribir *(mi decisión: un solo origen
  de verdad)*. Volver a una versión anterior de Taller abre bien el fichero pero pierde los
  fijados y colores elegidos después; se acepta.
- **Plegar con la seleccionada dentro**: se puede. La selección no cambia (la terminal sigue
  igual) y la cabecera del proyecto plegado se pinta con el fondo de seleccionada. Seleccionar una
  sesión oculta (⌘K, menú de la barra de menús, aviso) despliega su proyecto. Igual con la del
  panel derecho, con su fondo más tenue *(mi decisión)*.
- **Plegar**: clic en el triángulo o en la cabecera pliega/despliega. Plegado se guarda en
  `UserDefaults` `collapsedProjects` (sustituye a `collapsedGroups`). Plegado enseña el nº de
  sesiones y un punto con el color del peor estado.
- Los proyectos fijados no llevan una sección "Fijadas" aparte: van primero y la cabecera lleva un
  `pin.fill` pequeño en gris *(mi decisión: evita una cabecera más)*.

### 4. Cabecera de proyecto

- Alto ~26 pt. Triángulo · avatar del proyecto (el `SessionAvatarView` actual, 18 pt, con el color
  del proyecto) · nombre en 12 pt semibold, color de texto principal · nº de sesiones en gris ·
  `+` al pasar el ratón.
- **`+`** abre un menú: *Nueva sesión de Claude Code*, *Nueva terminal*, *Nuevo worktree…* (este
  solo si es repo), todas en la carpeta principal del proyecto.
- **Menú contextual**: Fijar/Dejar de fijar, Color ▸ (paleta actual), Plegar/Desplegar, Abrir en
  Finder, Cerrar todas las sesiones… (con confirmación si alguna trabaja, como el cierre actual).
- **Color**: pasa de sesión a proyecto. `UserDefaults` `projectColors: [clave: índice]`. Migración:
  el color elegido de la primera sesión del proyecto que tenga uno. Sin elegir, el de `RepoAvatar`
  por nombre, como hoy.
- Arrastrar una cabecera sobre otra del mismo bloque (fijados / resto) reordena proyectos: mueve
  todas sus sesiones en el registro detrás/delante de las del otro proyecto.

### 5. Fila de sesión

Sin avatar. Sangría bajo la cabecera (alineada con el nombre del proyecto).

- **Indicador de estado** a la izquierda (12 pt):
  - trabajando: anillo que gira despacio con el acento (estático con *Reducir movimiento*);
  - espera respuesta: punto naranja (el color de "Necesitan tu atención");
  - terminado (`idle`): ✓ pequeño en verde apagado;
  - sin arrancar / Claude cerrado: círculo vacío gris;
  - sesión de terminal: icono `terminal` en gris en lugar del indicador (las terminales no tienen
    estado de Claude).
- **Línea 1**: nombre de la sesión: la rama si es repo; el nombre propio si se renombró; la carpeta
  si no hay git. Si dos sesiones del proyecto tienen la misma rama (la misma carpeta abierta dos
  veces) se añade "· 2" *(mi decisión)*. A la derecha: ⌘N al pasar el ratón; ●/↑↓ de git como hoy.
- **Línea 2** (12 pt, gris secundario, una línea con corte al final):
  - trabajando: la actividad del hook ("Editando LoginView.swift", "Pensando");
  - espera: el mensaje de espera, en naranja;
  - terminado: tema de la conversación (o último prompt) · "hace 5 min";
  - terminal: "Terminal" y la carpeta en la que se abrió. No se sigue el directorio actual de la
    shell (no hay nada que lo haga hoy y no entra aquí) *(mi decisión)*.
- **Contexto**: barra de 2 pt al pie de la fila, ancho proporcional al %, color por nivel
  (`Theme.context(level)`); el número en `mono 11` a la derecha de la línea 2. Siempre visible
  cuando hay dato, no solo desde el 50 %.
- La barra de permiso (Permitir/Denegar) se queda igual, debajo.
- Menú contextual igual que hoy, sin *Color* (pasa a la cabecera) ni *Plegar grupo*, y con
  *Fijar proyecto*.
- Arrastrar una sesión sobre otra **del mismo proyecto** la reordena; a otro proyecto no se puede
  (sin línea de inserción). Arrastrarla a la zona de terminales para dividir, igual que hoy.

### 6. Necesitan tu atención

Igual que hoy: sale arriba, conserva su número y deja su hueco. Sus filas son filas de sesión
normales precedidas del nombre del proyecto: "Taller · develop" *(mi decisión: fuera de su sección
hace falta saber de qué proyecto es)*. Una barra vertical naranja de 2 pt a la izquierda del grupo.

### 7. Selección

Fondo de la fila seleccionada con el acento al ~18 % (hoy es un gris casi invisible) y el nombre en
semibold. La del panel derecho de la pantalla dividida, el mismo acento al ~8 %. Sin bordes.

### 8. Jerarquía de la barra

- Etiquetas de grupo ("Necesitan tu atención", "Abrir proyecto") en 11 pt semibold, mayúsculas
  pequeñas con algo de tracking, gris terciario.
- 10 pt de aire entre proyectos; 2 pt entre sesiones.
- El nombre del proyecto en texto principal, la rama en secundario: se lee de arriba abajo.

### 9. Abrir proyecto

`ProjectsSection` tal cual, con la cabecera renombrada a **Abrir proyecto** y plegada por defecto.
El punto azul de "abierta" se mantiene.

### 10. Reproductor compacto

- Por defecto, una fila de ~32 pt al pie: icono de barras (sonando) o pausa · título — artista en
  una línea con corte · ⏯ · ⏭. Fondo con el color del disco, más tenue que hoy.
- Clic en la fila (no en los botones) la despliega a la tarjeta actual con portada y barra de
  progreso; un chevron la vuelve a plegar. Se guarda en `UserDefaults` `playerExpanded`
  (por defecto `false`).
- La invitación a conectar y los estados sin música siguen en la tarjeta actual (ya son pequeños).
- Ningún control acepta el foco del teclado, como hoy.

## Lo que queda al constructor

- Nombres de tipos y cómo partir `SidebarLayout` (rehacerlo o uno nuevo `ProjectLayout`).
- Animaciones exactas de plegar y del anillo de "trabajando" (cortas, ≤ 0,2 s, respetando
  *Reducir movimiento*).
- Cómo se limpian `collapsedGroups` y el campo `pinned` antiguos (dejarlos sin leer basta).
- Qué hacer con `parentID` en código que ya no lo use (dejar el campo, quitar la lógica).
- Tamaños finos (pt) dentro de lo dicho.
- Actualizar `docs/checklist-manual.md` con las comprobaciones de esta barra.
