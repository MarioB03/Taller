# Visor de ficheros a la derecha de la terminal

## Por qué

Claude Code cita rutas constantemente (`Sources/App.swift:42`, `docs/`). Hoy un ⌘clic sobre
ellas saca al usuario de Taller: el fichero se abre en el editor por defecto y una carpeta se
enseña en Finder. Para echar un vistazo rápido a lo que Claude ha tocado o va a tocar, lo que se
quiere es verlo al lado de la terminal, sin cambiar de aplicación.

## Qué se hace

1. **⌘clic sobre una ruta que existe** (terminal de Claude Code y shell auxiliar) abre a la
   derecha el panel **Fichero** en vez de la aplicación externa. Las rutas se resuelven igual
   que ahora (`TerminalLink.resolve`: carpeta de la shell y luego la de la sesión). Las URL, los
   enlaces OSC 8 y las rutas de una shell remota siguen como hoy.
2. **⌘⌥clic** hace lo de antes: editor externo en su línea, o Finder (`TerminalFileOpener`).
3. **Fichero de texto**: el panel muestra el contenido en monoespaciada, con números de línea,
   solo lectura, sin coloreado de sintaxis. Si la ruta traía línea, se desplaza a ella y la
   resalta. La cabecera lleva la ruta (relativa a la carpeta de la sesión si cuelga de ella),
   y los botones *Abrir en editor*, *Mostrar en Finder*, *Actualizar* y *Cerrar*.
4. **Carpeta**: el panel lista su contenido, carpetas primero y luego ficheros, por nombre.
   Clic en una carpeta entra en ella; clic en un fichero lo abre en el mismo panel; un botón
   *Subir* va a la carpeta padre. *Atrás* vuelve a lo anterior (fichero o carpeta).
5. **No se muestra** (aviso con *Abrir en editor* / *Mostrar en Finder*): binarios (bytes nulos
   en el primer trozo o no decodificable como UTF-8), ficheros de más de 2 MB y lo que no se
   pueda leer. *Abrir en editor* pasa por `FileOpenPolicy`, como siempre: lo que no es seguro
   va a Finder.
6. **Hueco compartido con el panel de cambios**: el lado derecho tiene un único ocupante,
   *Cambios* o *Fichero*. Abrir uno cierra el otro; ⌘⇧D vuelve a *Cambios*. Mismo ancho
   (420 pt), misma regla de ir al lado o superpuesto según quepa, misma animación.

## Enfoques

- **A. Panel propio en el hueco del de cambios** (elegido): reutiliza el hueco, el ancho y la
  colocación; el panel de cambios no se toca. No se ven diff y fichero a la vez.
- B. Un panel con pestañas *Cambios | Fichero*: más interfaz y rehacer la cabecera de cambios.
- C. Abrir el fichero como segundo panel de la pantalla dividida: ese hueco es de sesiones;
  rompería el arrastre para dividir y el foco entre paneles.

## Límites y no-objetivos

- Solo lectura: no se edita, ni se guarda, ni se crea nada.
- Sin coloreado de sintaxis, sin vista previa de imágenes, Markdown o PDF.
- Nunca se ejecuta nada: leer un fichero no lo abre con ninguna aplicación.
- El panel no sigue a la sesión con foco: muestra lo último pulsado hasta cerrarlo.
- No vigila cambios en disco: se recarga con *Actualizar* o al volver a pulsar la ruta.

## Para quien lo construya

- Estado del hueco derecho en `WindowState` (hoy `changesOpen: Bool`) pasa a algo tipo
  `rightPanel: .none | .changes | .file`; menú, ⌘⇧D y `AppActions.setChangesOpen` se adaptan.
- La lectura (tamaño, detección de binario, listado de carpeta ordenado) va en `TallerCore` con
  tests; la lectura de disco, fuera del hilo principal.
- Ficheros grandes por debajo de 2 MB: pintar con `LazyVStack` o una `NSTextView`, lo que vaya
  fluido; es decisión de implementación.
- Ficheros ocultos en el listado: se muestran (el usuario de Taller los busca: `.env`, `.claude`).
