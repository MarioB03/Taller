# Plegado legible Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Que el plegado de grupos de la barra lateral se vea y se entienda: triángulo fijo en su columna, línea guía de las hijas y "N más" al plegar.

**Architecture:** Vista nueva `SessionGroupChrome.swift` con el triángulo y la línea guía; `SessionRow` la compone en una columna de 12 pt a la izquierda, fuera del botón y del fondo de la fila. La lógica (`SidebarLayout`, `AppModel.toggleGroup`) no cambia.

**Tech Stack:** SwiftUI, macOS 14, XcodeGen (`project.yml` incluye `Taller/` entero).

**Spec:** `docs/superpowers/specs/2026-12-09-plegado-legible-design.md`

## Global Constraints

- Solo colores de `Theme`; no se añaden colores nuevos ni se toca `Theme.swift`.
- Sin atajos de teclado nuevos. Sin código de red.
- Build Debug sin warnings nuevos (admitidos: `TerminalLink.swift:144`, `TerminalSession.swift:432`).
- `SessionRow.swift` se toca lo mínimo (otra rama lo edita).

## Review Focus

- Clic en el triángulo: pliega y no selecciona la fila ni empieza un arrastre.
- Hija seleccionada: la línea guía no queda tapada por el fondo de selección.
- Madre en espera: la cabeza provisional lleva el triángulo y la línea guía sigue a sus hijas.
- Arrastre: la línea de inserción y el atenuado siguen en su sitio con la columna nueva.
- Filas con barra de permiso: la línea guía cubre la fila entera, barra incluida.

Son de vista; se cubren con la checklist manual (Task 2), no con tests unitarios.

---

### Task 1: Columna de triángulo, línea guía y cápsula

**Files:**
- Create: `Taller/UI/SessionGroupChrome.swift`
- Modify: `Taller/UI/SessionRow.swift` (sangría, overlay del triángulo, contador `+N`)

**Interfaces:**
- Produces: `struct GroupDisclosure: View { let collapsed: Bool; let highlighted: Bool; let title: String; let action: () -> Void }` (columna de `width` pt, alto completo) y `struct GroupGuideLine: View` (1 pt, `Theme.controlBorder`); `enum SessionGroupChrome { static let columnWidth: CGFloat = 12 }`.

- [ ] Crear las dos vistas. Triángulo `chevron.right`/`chevron.down`, 9 pt semibold, `tertiaryText` → `secondaryText` con `highlighted`.
- [ ] En `SessionRow`: `HStack(spacing: 0) { columna; fila actual }`. La columna es `GroupDisclosure` en cabezas con hijas y vacía en el resto (incluida "Necesitan tu atención"). Las hijas no llevan columna: sangría = columna + 8 + avatar de la cabeza (22) + 3 ⇒ línea guía en x = columna + 8 + 11.
- [ ] Contador plegado: "N más" en cápsula `Theme.chipBackground`, texto `Theme.secondaryText`.
- [ ] Build Debug sin warnings nuevos; `swift test --package-path Packages/TallerCore` en verde.

### Task 2: Checklist manual y commit

- [ ] En `docs/checklist-manual.md`, sección "Anidado, fijadas y números": sustituir la comprobación del triángulo por las del diseño (visible sin ratón, clic no selecciona, línea guía, "N más", alineación).
- [ ] Commit en `feat/plegado-legible` (spec, plan, código y checklist), sin push.
