import AppKit
import SwiftUI
import TallerCore

/// Ruta de la carpeta actual encima del árbol de «Abrir proyecto»: `⌂ › Desarrollo › personal`.
///
/// - El primer trozo (`⌂` o `/`) lleva directo a esa carpeta.
/// - Los demás abren un menú con las carpetas de su madre (la suya con ✓); elegir una lleva a
///   ella, también la marcada, que es la forma de subir. Debajo, los recientes y «Otra carpeta…».
/// - Si no caben, los del medio se juntan en `…`, que abre un menú con ellos.
/// - A la derecha, el botón de entrar: menú «Entrar en…» con las subcarpetas de la actual.
///
/// No lee el disco: lo que enseñan los menús llega ya listado (`ProjectsTreeModel`).
struct PathBar: View {
    let folder: URL
    /// Subcarpetas de la carpeta actual (las del primer nivel del árbol).
    let subfolders: [ProjectFolder]
    /// Ruta de una madre → sus carpetas.
    let siblings: [String: [ProjectFolder]]
    let branches: [String: String]
    let recents: [String]
    let onGo: (URL) -> Void
    let onOther: () -> Void
    /// La terminal tiene algo delante (barra de la terminal): se ve atenuada y no responde.
    var isBusy = false

    /// Trozos visibles como mucho; el resto va en `…`.
    static let maxVisibleCrumbs = 4

    private var slots: [CrumbSlot] {
        BrowseLocation.collapse(BrowseLocation.crumbs(for: folder.path, home: NSHomeDirectory()),
                                maxVisible: Self.maxVisibleCrumbs)
    }

    var body: some View {
        HStack(spacing: 0) {
            let slots = slots
            ForEach(Array(slots.enumerated()), id: \.offset) { index, slot in
                if index > 0 { separator }
                view(for: slot, isLast: index == slots.count - 1)
            }
            Spacer(minLength: 4)
            enterMenu
        }
        .padding(.horizontal, 3)
        .frame(height: 28)
        .background(Theme.quietFill.opacity(0.75), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .opacity(isBusy ? 0.45 : 1)
        .disabled(isBusy)
        .modifier(BusyHelp(isBusy: isBusy))
    }

    /// La ayuda de «ocupada» solo cuando lo está: si no, cada trozo enseña la suya.
    private struct BusyHelp: ViewModifier {
        let isBusy: Bool

        func body(content: Content) -> some View {
            if isBusy {
                content.help("La terminal está ocupada")
            } else {
                content
            }
        }
    }

    // MARK: Trozos

    private var separator: some View {
        Image(systemName: "chevron.right")
            .font(.system(size: 8, weight: .semibold))
            .foregroundStyle(Theme.tertiaryText.opacity(0.7))
            .padding(.horizontal, 1)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private func view(for slot: CrumbSlot, isLast: Bool) -> some View {
        switch slot {
        case .crumb(let crumb) where crumb.isRoot:
            Button { go(crumb.path) } label: {
                crumbLabel {
                    if crumb.name == "~" {
                        Image(systemName: "house")
                            .font(.system(size: 11))
                    } else {
                        Text("/").font(Theme.chrome(12))
                    }
                }
                .foregroundStyle(isLast ? Theme.text : Theme.secondaryText)
            }
            .buttonStyle(.plain)
            .help(crumb.name == "~" ? "Ir a la carpeta de usuario" : "Ir a la raíz del disco")
            .accessibilityLabel(crumb.name == "~" ? "Ir a la carpeta de usuario" : "Ir a la raíz del disco")
        case .crumb(let crumb):
            // Como en `ProjectHeader`: la etiqueta del `Menu` solo lleva el texto; el estilo va
            // fuera, porque `.borderlessButton` se salta los modificadores de dentro.
            // Todos los trozos se pueden recortar; el último es el que más aguanta.
            Menu {
                siblingItems(for: crumb)
            } label: {
                Text(crumb.name)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .font(Theme.chrome(12).weight(isLast ? .semibold : .regular))
            .foregroundStyle(isLast ? Theme.text : Theme.secondaryText)
            .lineLimit(1)
            .truncationMode(.middle)
            .modifier(CrumbChrome())
            .frame(minWidth: 24)
            .layoutPriority(isLast ? 2 : 1)
            .help(crumb.path)
            .accessibilityLabel("Ir a \(crumb.name)")
        case .ellipsis(let hidden):
            Menu {
                ForEach(hidden, id: \.path) { crumb in
                    Button(crumb.name) { go(crumb.path) }
                }
            } label: {
                Text("…")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .font(Theme.chrome(12))
            .foregroundStyle(Theme.secondaryText)
            .fixedSize()
            .modifier(CrumbChrome())
            .help("Carpetas intermedias")
            .accessibilityLabel("Carpetas intermedias")
        }
    }

    private func crumbLabel<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content().modifier(CrumbChrome())
    }

    /// Hueco y resalte al pasar el ratón de cada trozo y del botón de entrar.
    private struct CrumbChrome: ViewModifier {
        func body(content: Content) -> some View {
            content
                .padding(.horizontal, 6)
                .frame(height: 22)
                .contentShape(Rectangle())
                .hoverHighlight(cornerRadius: 6)
        }
    }

    /// Menú de un trozo: las carpetas de su madre, la suya marcada; luego recientes y Finder.
    @ViewBuilder
    private func siblingItems(for crumb: PathCrumb) -> some View {
        let parent = (crumb.path as NSString).deletingLastPathComponent
        let folders = siblings[parent] ?? []
        if folders.isEmpty {
            // Aún sin listar (o sin permiso): al menos se puede ir al propio trozo.
            Button(crumb.name) { go(crumb.path) }
        } else {
            ForEach(folders, id: \.path) { sibling in
                Toggle(isOn: Binding(get: { sibling.path == crumb.path }, set: { _ in go(sibling.path) })) {
                    Text(itemTitle(sibling))
                }
            }
        }
        if !recents.isEmpty {
            Divider()
            Section("Recientes") {
                ForEach(recents, id: \.self) { path in
                    Button(ProjectFolders.displayPath(URL(fileURLWithPath: path))) { go(path) }
                }
            }
        }
        Divider()
        Button("Otra carpeta…", action: onOther)
    }

    // MARK: Entrar

    private var enterMenu: some View {
        Menu {
            Section("Entrar en…") {
                ForEach(subfolders, id: \.path) { sub in
                    Button {
                        go(sub.path)
                    } label: {
                        Label(itemTitle(sub), systemImage: sub.isGitRepo ? "arrow.triangle.branch" : "folder")
                    }
                }
            }
        } label: {
            Image(systemName: "folder")
        }
        .menuStyle(.borderlessButton)
        // El ▾ nativo hace de flecha: dice que abre un menú.
        .menuIndicator(.visible)
        .font(.system(size: 12))
        .foregroundStyle(Theme.iconText)
        .fixedSize()
        .modifier(CrumbChrome())
        .disabled(subfolders.isEmpty)
        .help(subfolders.isEmpty ? "Esta carpeta no tiene subcarpetas" : "Entrar en una subcarpeta")
        .accessibilityLabel("Entrar en una subcarpeta de \(folder.lastPathComponent)")
    }

    // MARK: Apoyo

    /// Nombre y, si es un repo con rama conocida, la rama.
    private func itemTitle(_ folder: ProjectFolder) -> String {
        guard let branch = branches[folder.path] else { return folder.name }
        return "\(folder.name)   \(branch)"
    }

    private func go(_ path: String) {
        onGo(URL(fileURLWithPath: path, isDirectory: true))
    }
}

/// Lo que enseñan los menús de una `PathBar` que no tiene árbol debajo (la de la terminal):
/// subcarpetas de la carpeta con sus ramas, y las madres de los trozos. Se lee fuera del hilo
/// principal al cambiar de carpeta; lo que llegue de una carpeta anterior se descarta.
@Observable @MainActor
final class PathMenus {
    private(set) var folder: URL?
    private(set) var subfolders: [ProjectFolder] = []
    private(set) var siblings: [String: [ProjectFolder]] = [:]
    private(set) var branches: [String: String] = [:]

    func show(_ folder: URL) {
        guard folder != self.folder else { return }
        self.folder = folder
        subfolders = []
        siblings = [:]
        branches = [:]
        Task {
            async let level = Task.detached(priority: .userInitiated) {
                FolderTree.level(atPath: folder.path)
            }.value
            async let parents = Self.siblingLevels(for: folder)
            let (listed, siblings) = await (level, parents)
            guard folder == self.folder else { return }
            subfolders = listed.folders
            branches = listed.branches
            self.siblings = siblings
        }
    }

    /// Las madres de cada trozo de la ruta de `folder` que abre menú (todos menos el primero),
    /// listadas fuera del hilo principal. Solo los nombres: no se mira dentro de cada carpeta
    /// (ni `.git` ni rama), para que listar `~` no haga que macOS pida permiso para Escritorio,
    /// Documentos o Descargas.
    nonisolated static func siblingLevels(for folder: URL) async -> [String: [ProjectFolder]] {
        let parents = BrowseLocation.crumbs(for: folder.path, home: NSHomeDirectory())
            .filter { !$0.isRoot }
            .map { ($0.path as NSString).deletingLastPathComponent }
        return await Task.detached(priority: .utility) {
            Dictionary(parents.map {
                ($0, ProjectFolders.list(in: URL(fileURLWithPath: $0, isDirectory: true), detectRepos: false))
            }) { first, _ in first }
        }.value
    }
}
