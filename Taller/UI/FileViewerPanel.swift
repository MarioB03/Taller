import AppKit
import PDFKit
import SwiftUI
import TallerCore

/// Visor de ficheros (⌘clic en una ruta de la terminal): el texto de un fichero, en su línea, o
/// el contenido de una carpeta para ir entrando. Solo lectura: no edita, no crea y no ejecuta.
struct FileViewerPanel: View {
    let viewer: FileViewerModel
    let width: CGFloat
    let onClose: () -> Void
    /// Markdown como texto (con números de línea) en lugar de con formato.
    @State private var markdownSource = false

    var body: some View {
        VStack(spacing: 0) {
            header
            Rectangle().fill(Theme.border).frame(height: 1)
            content
        }
        .frame(width: width)
        .background(Theme.background)
        // Recarga sola lo que cambie en disco mientras se ve.
        .onAppear(perform: viewer.startWatching)
        .onDisappear(perform: viewer.stopWatching)
        .onExitCommand(perform: onClose)
    }

    private var isMarkdown: Bool {
        if case .text(_, _, true) = viewer.state { return true }
        return false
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
            if isMarkdown {
                headerButton(markdownSource ? "doc.richtext" : "chevron.left.forwardslash.chevron.right",
                             help: markdownSource ? "Ver con formato" : "Ver el texto") { markdownSource.toggle() }
            }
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
        case .missing(let nearest):
            missing(nearest)
        case .image(let path):
            ImagePreview(path: path, revision: viewer.revision)
        case .pdf(let path):
            PDFPreview(path: path, revision: viewer.revision)
        case .directory(let entries) where entries.isEmpty:
            message("Carpeta vacía")
        case .directory(let entries):
            directoryList(entries)
        case .text(let lines, let target, let markdown):
            let path = viewer.history.current?.path ?? ""
            FileTextView(lines: lines, target: target,
                         language: SyntaxHighlighter.language(forPath: path),
                         markdown: markdown && !markdownSource,
                         identity: viewer.history.current, onEscape: onClose)
        }
    }

    /// Lo pulsado ya no existe (o la ruta está mal escrita): se dice, y se ofrece la carpeta más
    /// cercana que sí existe.
    private func missing(_ nearest: String?) -> some View {
        VStack(spacing: 12) {
            Text("No existe")
                .font(Theme.chrome(12))
                .foregroundStyle(Theme.tertiaryText)
            if let nearest {
                Button("Ver \(FilePreview.displayPath(nearest, base: viewer.baseDirectory))") {
                    viewer.navigate(to: .directory(path: nearest))
                }
                .controlSize(.small)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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

/// Una imagen, encajada al ancho del panel sin agrandarla. Se lee fuera del hilo principal, una
/// vez por fichero y versión.
private struct ImagePreview: View {
    let path: String
    let revision: Int
    @State private var image: NSImage?
    @State private var failed = false

    var body: some View {
        Group {
            if let image {
                ScrollView(.vertical) {
                    Image(nsImage: image)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fit)
                        .frame(maxWidth: image.size.width)
                        .padding(12)
                        .frame(maxWidth: .infinity)
                }
            } else {
                Text(failed ? "No se puede leer la imagen" : "Leyendo…")
                    .font(Theme.chrome(12))
                    .foregroundStyle(Theme.tertiaryText)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .task(id: "\(path)#\(revision)") {
            let path = path
            let data = await Task.detached(priority: .userInitiated) {
                FileManager.default.contents(atPath: path)
            }.value
            image = data.flatMap(NSImage.init(data:))
            failed = image == nil
        }
    }
}

/// Un PDF con PDFKit, a lo ancho del panel.
private struct PDFPreview: NSViewRepresentable {
    let path: String
    let revision: Int

    func makeNSView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.backgroundColor = .clear
        return view
    }

    func updateNSView(_ view: PDFView, context: Context) {
        let key = "\(path)#\(revision)"
        guard view.identifier?.rawValue != key else { return }
        view.identifier = NSUserInterfaceItemIdentifier(key)
        view.document = PDFDocument(url: URL(fileURLWithPath: path))
    }
}
