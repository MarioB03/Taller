# Ruta navegable en «Abrir proyecto» (barra lateral)

Fecha: 2026-12-17 · Tamaño: cambio pequeño-mediano

## Para qué

Hoy la sección «Abrir proyecto» y ⌘N solo enseñan lo que cuelga de una carpeta raíz fija
(Ajustes › Carpeta de proyectos, `~/Desarrollo` por defecto). Abrir una sesión fuera de ella
obliga a ir al panel del Finder. El usuario quiere moverse por carpetas a golpe de clic, como en
Warp, sin escribir rutas ni comandos.

## Objetivos

- Llegar a cualquier carpeta del disco desde la barra lateral solo con clics.
- Que se entienda a la primera: ruta visible y un botón claro para bajar.
- Un único concepto de «dónde estoy»: se elimina la carpeta raíz de Ajustes.

## No objetivos

- Escribir rutas o autocompletarlas (descartado por el usuario: «nada de comandos»).
- Cambiar la carpeta de una sesión ya abierta (Claude Code la fija al arrancar).
- Favoritos o carpetas fijadas.

## Anti-objetivos

- Dos conceptos que se pisen (raíz de Ajustes + carpeta navegada): es lo que el usuario rechazó.
- Cajas con borde o colores nuevos: se sigue la línea «más nativo, menos IA» de la barra.

## Enfoques considerados

- **A · Ruta dentro de ⌘N.** Descartado por el usuario: lo quiere en la barra lateral.
- **B · Ruta en la barra lateral (elegido).** Encima del árbol de «Abrir proyecto».
- Para bajar: flecha → en cada fila, o botón «Ir a…» fijo. El usuario eligió un botón al final
  de la ruta que abre las subcarpetas.

## Diseño (lo que ve el usuario)

Encima del árbol, una cápsula de fondo muy suave con la ruta en trozos: `⌂ › Desarrollo › personal`.
A la derecha de la cápsula, un botón con icono de carpeta con flecha hacia dentro y ▾
(ayuda: «Entrar en una subcarpeta»).

- **Botón de entrar:** menú nativo «Entrar en…» con las subcarpetas de la carpeta actual (repos con
  avatar y rama; carpetas normales con icono). Elegir una te lleva a ella.
- **Pinchar un trozo de la ruta:** menú nativo con las carpetas hermanas de ese nivel (la actual
  marcada con ✓), separador, «Recientes» (los de ⌘N) y «Otra carpeta…» (panel del Finder).
  Elegir una te lleva a ella. La casa es `~`.
- **Moverse** = el árbol de debajo pasa a mostrar esa carpeta (se pliega lo desplegado). Abrir
  sesión no cambia: doble clic en un repo o el botón +.
- Rutas largas: los trozos intermedios se colapsan en `…` (que también abre menú) para que quepan
  en la barra estrecha; la casa y el último trozo siempre visibles.
- La carpeta actual se guarda y se recupera al volver a abrir Taller. Si ya no existe, se sube al
  primer antecesor que exista.

## Carpeta raíz de Ajustes: fuera

- Se quita «Carpeta de proyectos» de Ajustes y el botón ↺ del boceto.
- La primera vez, la carpeta actual es la raíz que el usuario tuviera guardada (`projectsRoot`)
  o, si no, `~/Desarrollo` si existe, o `~`. Luego `projectsRoot` deja de leerse.
- **Mi decisión, a confirmar:** ⌘N usa la misma carpeta actual que la barra lateral (árbol y
  búsqueda de repos por debajo de ella), y el panel «Otra carpeta…» arranca ahí. Así solo hay
  un «dónde estoy» en toda la app.

## Restricciones

- Sin red, sin escribir en `~/.claude`.
- Lectura de disco fuera del hilo principal, como ya hace `FolderTree.level`.
- Lógica pura (trozos de la ruta, colapso, recuperación de carpeta inexistente, migración) en
  `TallerCore` con tests; la vista en `ProjectsSection.swift`.

## Lo que queda al implementador

- Umbral exacto de colapso de la ruta según el ancho.
- Orden en el menú de hermanas (el mismo que `ProjectFolders.list`: sin ocultos ni paquetes).
- Texto de ayuda y de accesibilidad de cada trozo y del botón.
