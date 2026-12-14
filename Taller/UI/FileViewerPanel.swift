import AppKit
import SwiftUI
import TallerCore

/// Visor de ficheros (⌘clic en una ruta de la terminal): el texto de un fichero, en su línea, o
/// el contenido de una carpeta para ir entrando. Solo lectura: no edita, no crea y no ejecuta.
struct FileViewerPanel: View {
    let viewer: FileViewerModel
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            header
            Rectangle().fill(Theme.border).frame(height: 1)
            content
        }
        .frame(width: ChangesPanel.width)
        .background(Theme.background)
    }

    // MARK: Cabecera

    private var header: some View {
        HStack(spacing: 2) {
            headerButton("chevron.left", help: "Atrás", enabled: viewer.history.canGoBack, action: viewer.goBack)
            headerButton("arrow.up", help: "Subir", enabled: viewer.history.canGoUp, action: viewer.goUp)
            Text(title)
                .font(Theme.chrome(13, .semibold))
                .lineLimit(1)
                .truncationMode(.head)
                .help(viewer.history.current?.path ?? "")
                .padding(.leading, 4)
            Spacer(minLength: 4)
            headerButton("square.and.pencil", help: "Abrir en editor", action: openInEditor)
            headerButton("folder", help: "Mostrar en Finder", action: revealInFinder)
            headerButton("arrow.clockwise", help: "Actualizar", action: viewer.reload)
            headerButton("xmark", help: "Cerrar", action: onClose)
        }
        .padding(.horizontal, 6)
        .frame(height: Theme.toolbarHeight)
    }

    private var title: String {
        guard let path = viewer.history.current?.path else { return "Fichero" }
        return FilePreview.displayPath(path, base: viewer.baseDirectory)
    }

    private func headerButton(_ symbol: String, help: String, enabled: Bool = true,
                              action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12))
                .foregroundStyle(Theme.tertiaryText)
                .frame(width: 26, height: 26)
                .contentShape(Rectangle())
                .hoverHighlight()
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.4)
        .help(help)
        .accessibilityLabel(help)
    }

    // MARK: Acciones

    /// Mismo camino que ⌘⌥clic: lo que no es seguro abrir (ejecutables, scripts, `.app`,
    /// carpetas) se señala en Finder.
    private func openInEditor() {
        guard let current = viewer.history.current else { return }
        let line: Int? = if case .file(_, let line) = current { line } else { nil }
        TerminalFileOpener.open(TerminalLink.Resolved(path: current.path, line: line))
    }

    private func revealInFinder() {
        guard let path = viewer.history.current?.path else { return }
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
    }

    // MARK: Contenido

    @ViewBuilder
    private var content: some View {
        switch viewer.state {
        case .loading:
            message("Leyendo…")
        case .binary:
            message("Fichero binario", withActions: true)
        case .tooLarge(let bytes):
            message("Fichero demasiado grande (\(ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)))",
                    withActions: true)
        case .unreadable:
            message("No se puede leer", withActions: true)
        case .directory(let entries) where entries.isEmpty:
            message("Carpeta vacía")
        case .directory(let entries):
            directoryList(entries)
        case .text(let lines, let target):
            TextLines(lines: lines, target: target)
                .id(viewer.history.current)
        }
    }

    private func message(_ text: String, withActions: Bool = false) -> some View {
        VStack(spacing: 12) {
            Text(text)
                .font(Theme.chrome(12))
                .foregroundStyle(Theme.tertiaryText)
            if withActions {
                HStack(spacing: 8) {
                    Button("Abrir en editor", action: openInEditor)
                    Button("Mostrar en Finder", action: revealInFinder)
                }
                .controlSize(.small)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func directoryList(_ entries: [DirectoryEntry]) -> some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(entries, id: \.path) { entry in
                    DirectoryRow(entry: entry) {
                        viewer.navigate(to: entry.isDirectory
                            ? .directory(path: entry.path)
                            : .file(path: entry.path, line: nil))
                    }
                }
            }
            .padding(.vertical, 6)
        }
        .id(viewer.history.current)
    }
}

/// Una fila del listado de una carpeta.
private struct DirectoryRow: View {
    let entry: DirectoryEntry
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: entry.isDirectory ? "folder" : "doc")
                .font(.system(size: 12))
                .foregroundStyle(entry.isDirectory ? Theme.accentText : Theme.tertiaryText)
                .frame(width: 16)
            Text(entry.name)
                .font(Theme.chrome(12))
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 4)
            if entry.isDirectory {
                Image(systemName: "chevron.right")
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.mutedText)
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 26)
        .background(hovering ? Theme.hoverFill : .clear)
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture(perform: action)
    }
}

/// El texto de un fichero con sus números de línea; salta a `target` y la resalta.
private struct TextLines: View {
    let lines: [String]
    let target: Int?

    private var numberWidth: CGFloat { CGFloat(String(lines.count).count) * 7.5 + 4 }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView([.vertical, .horizontal]) {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(lines.indices, id: \.self) { index in
                        row(number: index + 1, text: lines[index])
                    }
                }
                .padding(.vertical, 6)
                .textSelection(.enabled)
            }
            .onAppear { scroll(proxy) }
            .onChange(of: target) { scroll(proxy) }
        }
    }

    private func row(number: Int, text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(String(number))
                .font(Theme.mono(11))
                .foregroundStyle(Theme.mutedText)
                .frame(width: numberWidth, alignment: .trailing)
            // Una línea vacía conserva su alto; una enorme se recorta (`FilePreview.displayLine`).
            Text(text.isEmpty ? " " : FilePreview.displayLine(text))
                .font(Theme.mono(12))
                .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, 10)
        .frame(minHeight: 17, alignment: .leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(number == target ? Theme.selectedRow : .clear)
        .id(number)
    }

    private func scroll(_ proxy: ScrollViewProxy) {
        guard let target else { return }
        // Tras el primer pintado: antes, la fila perezosa aún no existe.
        DispatchQueue.main.async { proxy.scrollTo(target, anchor: .center) }
    }
}
