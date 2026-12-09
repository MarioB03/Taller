# Plegado legible de las sesiones anidadas

## Por qué

Plegar y desplegar un grupo de la barra lateral "no se entiende ni se ve". El triángulo actual
(`SessionRow.groupToggle`) mide 7 pt, va en `mutedText`, solo aparece al pasar el ratón por la
cabeza y se superpone al margen de la fila pegado al avatar. Desplegado, nada une las hijas con su
madre salvo 18 pt de sangría; plegado, el `+3` parece un contador cualquiera.

## Objetivos

- Ver sin pasar el ratón qué sesiones tienen hijas y si están plegadas.
- Un blanco de clic claro que no seleccione la fila.
- Ver a qué madre pertenece cada hija.
- El mismo gesto que la sección Proyectos (y Finder): triángulo a la izquierda, en su columna.

No objetivos: cambiar qué se anida, el orden, el arrastre, ⌘1…⌘9, el menú contextual ni VoiceOver
(siguen *Plegar grupo* / *Desplegar grupo*). Sin atajos nuevos, sin colores nuevos en `Theme`.

## Enfoques

- **A. Columna fija de triángulo + línea guía** (elegido): patrón ya conocido en la app; cuesta
  ~12 pt de ancho y tocar la sangría de `SessionRow`.
- B. Fila de resumen al final del grupo ("▸ 3 sesiones anidadas"): texto explícito, pero añade una
  fila por grupo desplegado en una barra que va justa de alto.
- C. Insignia `▸ 3` a la derecha de la cabeza: compite con ⌘N y el % de contexto y queda lejos
  del árbol.

## Diseño

- Toda fila de Fijadas, Sesiones y *Necesitan tu atención* reserva a la izquierda una columna de
  12 pt, fuera del fondo de selección y del botón de la fila. Así todas las filas de primer nivel
  quedan alineadas, tengan o no hijas.
- En la cabeza de un grupo (real o provisional) la columna lleva el triángulo, **siempre visible**:
  `chevron.right` / `chevron.down` a 9 pt, `Theme.tertiaryText`, `Theme.secondaryText` al pasar
  el ratón por la fila. La zona de clic es toda la columna a lo alto de la fila; el clic pliega o
  despliega y no selecciona. Ayuda y etiqueta de accesibilidad como hoy.
- Las hijas cuelgan de una línea vertical de 1 pt en `Theme.controlBorder`, alineada con el centro
  del avatar de la madre, que cubre la altura de cada hija y el hueco entre filas, de modo que el
  grupo se lee como un bloque. La sangría de la hija crece lo justo para que su fondo de selección
  empiece a la derecha de la línea.
- Plegado, `+3` pasa a "3 más" en una cápsula (`Theme.chipBackground`, texto `Theme.secondaryText`).
- Triángulo y línea van en un fichero nuevo (`SessionGroupChrome.swift`); en `SessionRow` solo
  cambian la sangría, quitar el overlay del triángulo viejo y el texto del contador, porque otra
  rama está tocando `SessionRow.swift`.

## Lo que queda al constructor

Medidas finas (sangría exacta de la hija, ajuste vertical del triángulo con la primera línea del
nombre) y si la línea guía de la última hija acaba al pie de la fila o a media altura.

## Pruebas

Lógica de `SidebarLayout` sin cambios (los tests existentes siguen en verde). Comprobaciones a mano
nuevas en `docs/checklist-manual.md`, sección "Anidado, fijadas y números".
