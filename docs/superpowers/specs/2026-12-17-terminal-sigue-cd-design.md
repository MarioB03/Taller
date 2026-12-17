# Las terminales siguen su `cd` y una ruta que hace el `cd`

Fecha: 2026-12-17 · Tamaño: cambio pequeño-mediano · Sigue a `2026-12-17-ruta-barra-lateral-design.md`

## Para qué

Una sesión de terminal abierta en `~/Desarrollo` en la que se hace `cd Desktop` sigue agrupada y
nombrada como `Desarrollo` en la barra lateral: Taller solo conoce la carpeta con la que se abrió.
Además, el usuario quiere moverse de carpeta en la terminal con clics, como en la ruta de
«Abrir proyecto», sin escribir el `cd`.

## Objetivos

- Las sesiones **de terminal** reflejan la carpeta real de su shell: grupo de proyecto, nombre y
  carpeta con la que se reabren.
- Una ruta pinchable en la barra superior de una sesión de terminal que hace el `cd` por el usuario.

## No objetivos

- Sesiones de Claude Code (`kind == .claude`): no siguen el `cd` ni llevan la ruta («en Claude no
  navego»). Tampoco una terminal mientras tiene un `claude` a mano dentro.
- Shells que no sean zsh (la de Taller es la integración de zsh; las demás siguen como hoy, salvo
  que su prompt ya mande OSC 7, que también vale).

## Anti-objetivos

- Escribir en una terminal ocupada (Claude, vim, un `npm test`…): nunca se mandan teclas si la
  shell no está sola en primer plano.
- Red, cuentas o tocar los ficheros del usuario: solo el `.zshrc` generado de Taller.

## Enfoques

- **A · La shell avisa con OSC 7 (elegido).** El `.zshrc` de Taller (ya se carga antes del del
  usuario) añade un hook `chpwd` que manda `ESC ] 7 ; file://host/ruta BEL`, como VS Code o Ghostty.
  SwiftTerm ya lo recibe (`hostCurrentDirectoryUpdate`). Instantáneo y sin sondeos.
- B · Preguntar al sistema la carpeta del proceso de la shell cada poco (`proc_pidinfo`). Vale para
  cualquier shell, pero llega tarde y gasta en cada vuelta. Descartado.

## Diseño

1. **OSC 7 desde zsh.** Al final del `.zshrc` generado, una función `__taller_osc7` (con la ruta
   codificada como URL) enganchada a `chpwd` y llamada una vez al arrancar.
2. **Seguir el `cd`.** Cuando la terminal principal de una sesión de terminal (sin Claude dentro)
   informa de una carpeta local distinta de la suya: se actualiza la ruta del registro (se guarda;
   al reabrir arranca ahí), la carpeta de la terminal para los enlaces, el nombre (salvo nombre
   propio) y se vuelve a calcular su proyecto con git (`refreshGit`), que la recoloca en la barra.
   Una carpeta remota (ssh) se ignora.
3. **Ruta en la barra superior.** En las sesiones de terminal, la `PathBar` de «Abrir proyecto»
   (mismos trozos, menús, «Entrar en…», recientes y «Otra carpeta…») a la derecha de la barra,
   apuntando a la carpeta de la sesión. Elegir una carpeta manda a la terminal `Ctrl-U` (borra lo
   escrito), `cd -- '<ruta>'` y ↵, y devuelve el foco a la terminal.
4. **Terminal ocupada.** Si hay algo delante de la shell, la ruta se ve atenuada, no responde y
   dice «La terminal está ocupada». Se comprueba en el temporizador que ya existe y tras cada
   tecla; y otra vez justo antes de mandar el `cd`.

## Lo que queda al implementador

- Dónde exactamente cabe la ruta en la barra (con ancho mínimo para no pisar el resto).
- Recortes de texto y accesibilidad de la ruta en la barra.
