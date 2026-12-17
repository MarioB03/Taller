import SwiftUI
import TallerCore

/// Barra superior de la sesión con foco: nombre, rama, diff, estado y botones.
struct SessionToolbar: View {
    let session: SessionModel
    let isSplit: Bool
    let sessionCount: Int
    /// Color elegido para el avatar; `nil` es el automático.
    var colorIndex: Int? = nil
    /// Barra lateral plegada: se deja el hueco de los botones de la ventana a la izquierda.
    var sidebarCollapsed = false
    let actions: AppActions

    /// Sesión en la que hay un `/clear` pendiente de confirmar (el diálogo la recuerda aunque
    /// entretanto cambie la sesión con foco).
    @State private var clearTarget: ClearTarget?
    /// Menús de la ruta de una sesión de terminal (sus subcarpetas y las madres de los trozos).
    @State private var pathMenus = PathMenus()
    /// Recientes de ⌘N, para los menús de la ruta.
    var recentPaths: [String] = []

    /// La ruta que hace el `cd` solo va en las sesiones de terminal sin Claude dentro.
    private var showsPathBar: Bool {
        session.recordKind == .terminal && !session.hostsClaude && !session.folderMissing
    }

    private struct ClearTarget: Identifiable {
        let id: UUID
        let name: String
    }

    var body: some View {
        HStack(spacing: 16) {
            HStack(spacing: 14) {
                HStack(spacing: 8) {
                    SidebarToggleButton(collapsed: sidebarCollapsed, action: actions.toggleSidebar)
                    SessionAvatarView(name: session.displayName, kind: session.kind, size: 16, colorIndex: colorIndex)
                    Text(session.displayName)
                        .font(Theme.chrome(14, .semibold))
                        .lineLimit(1)
                }
                if let git = session.git {
                    branchChip(git.branch, worktree: git.isLinkedWorktree)
                    Button(action: actions.toggleChanges) {
                        diff(git)
                    }
                    .buttonStyle(.plain)
                    .help("Ver los cambios ⌘⇧D")
                    let sync = SessionText.aheadBehind(ahead: git.ahead, behind: git.behind)
                    if !sync.isEmpty {
                        Text(sync)
                            .font(Theme.mono(12))
                            .foregroundStyle(Theme.tertiaryText)
                            .lineLimit(1)
                            .help("Respecto a la rama remota: " + SessionText.aheadBehindSummary(ahead: git.ahead, behind: git.behind))
                            .accessibilityLabel(SessionText.aheadBehindSummary(ahead: git.ahead, behind: git.behind))
                    }
                }
                StatusPill(status: session.status, kind: session.kind)
                if let usage = session.tokenUsage {
                    contextControl(usage, gauge: session.contextGauge)
                }
            }
            .layoutPriority(1)

            Spacer(minLength: 0)

            if showsPathBar {
                PathBar(
                    folder: URL(fileURLWithPath: session.record.path, isDirectory: true),
                    subfolders: pathMenus.subfolders,
                    siblings: pathMenus.siblings,
                    branches: pathMenus.branches,
                    recents: recentPaths,
                    onGo: { actions.changeDirectory(to: $0, for: session.id) },
                    onOther: { actions.chooseDirectory(for: session.id) },
                    isBusy: session.terminalBusy
                )
                .frame(minWidth: 140, maxWidth: 320)
                .task(id: session.record.path) {
                    pathMenus.show(URL(fileURLWithPath: session.record.path, isDirectory: true))
                }
            }

            HStack(spacing: 2) {
                // Siempre habilitado; con una sola sesión la ayuda lo explica y no hace nada.
                iconButton("rectangle.split.2x1",
                           label: SessionText.splitActionTitle(isSplit: isSplit, sessionCount: sessionCount) ?? "Dividir pantalla",
                           help: SessionText.splitButtonHelp(isSplit: isSplit, sessionCount: sessionCount),
                           isOn: isSplit, action: actions.toggleSplit)
                if session.xcodeProject != nil {
                    iconButton("chevron.left.forwardslash.chevron.right", label: "Abrir en Xcode", help: "Abrir en Xcode") {
                        actions.openInXcode(session)
                    }
                }
                iconButton("folder", label: "Abrir en Finder", help: "Abrir en Finder") {
                    actions.openInFinder(session)
                }
                .disabled(session.folderMissing)
            }
        }
        // El botón de la barra lateral ya trae su margen interior.
        .padding(.leading, sidebarCollapsed ? Theme.trafficLightsWidth : 12)
        .padding(.trailing, 12)
        .frame(height: Theme.toolbarHeight)
    }

    private func branchChip(_ branch: String, worktree: Bool) -> some View {
        HStack(spacing: 5) {
            Image(systemName: worktree ? "square.on.square.dashed" : "arrow.triangle.branch")
                .font(.system(size: 11))
                .foregroundStyle(Theme.mutedText)
            Text(branch)
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .font(Theme.mono(12))
        .foregroundStyle(Theme.secondaryText)
        .help(worktree ? "Worktree en la rama \(branch)" : "Rama \(branch)")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(worktree ? "Worktree, rama \(branch)" : "Rama \(branch)")
    }

    /// El chip de contexto; desde el 70 % es un menú con lo que conviene hacer (`ContextActions`).
    /// Solo con Claude Code abierto: las órdenes se escriben en su terminal.
    @ViewBuilder
    private func contextControl(_ usage: TokenUsage, gauge: ContextGauge?) -> some View {
        let level = gauge?.level ?? .normal
        // La skill de handoff solo importa desde el 85 %: no se mira el disco en cada repintado.
        let options = ContextActions.actions(
            level: level, handoffAvailable: level >= .critical && ContextActions.handoffAvailable())
        let id = session.id
        Group {
            if options.isEmpty || session.terminal == nil || session.shellExited || session.status == .claudeExited {
                tokensChip(usage, gauge: gauge)
            } else {
                let ready = actions.canSendCommand(to: session)
                Menu {
                    Section(ready ? "Contexto al \(gauge?.percent ?? 0) %" : "Disponible cuando Claude termine") {
                        ForEach(options, id: \.command) { option in
                            Button("\(option.title) (\(option.command))") {
                                if option.needsConfirmation {
                                    clearTarget = ClearTarget(id: id, name: session.displayName)
                                } else {
                                    actions.sendCommand(option.command, to: id)
                                }
                            }
                            .disabled(!ready)
                        }
                    }
                } label: {
                    tokensChip(usage, gauge: gauge)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
            }
        }
        .confirmationDialog("¿Empezar una conversación nueva en \(clearTarget?.name ?? "")?",
                            isPresented: Binding(get: { clearTarget != nil }, set: { if !$0 { clearTarget = nil } }),
                            presenting: clearTarget) { target in
            Button("Empezar de cero (/clear)", role: .destructive) {
                actions.sendCommand("/clear", to: target.id)
            }
            Button("Cancelar", role: .cancel) {}
        } message: { _ in
            Text("Claude Code olvidará la conversación actual. Si quieres conservar el estado, guarda antes un handoff.")
        }
    }

    /// Contexto ocupado en % (color según 50 / 70 / 85 %). La ayuda da el desglose de tokens.
    private func tokensChip(_ usage: TokenUsage, gauge: ContextGauge?) -> some View {
        var lines: [String] = []
        if let gauge {
            // Con el % de Claude Code la ventana de Taller no cuenta: sería otra cifra.
            let detail = gauge.reportedPercent == nil
                ? "\(SessionText.tokens(gauge.context)) de \(SessionText.tokens(gauge.window))"
                : "según Claude Code, \(SessionText.tokens(gauge.context)) tokens"
            lines.append("Contexto: \(gauge.percent) % (\(detail)) · \(gauge.level.advice)")
        }
        lines += [
            "Tokens de esta conversación: \(SessionText.tokens(usage.total))",
            "Entrada \(SessionText.tokens(usage.input)) · salida \(SessionText.tokens(usage.output))",
            "Caché: leída \(SessionText.tokens(usage.cacheRead)) · escrita \(SessionText.tokens(usage.cacheCreation))",
        ]
        let level = gauge?.level ?? .normal
        return HStack(spacing: 5) {
            if level >= .warning {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 10, weight: .semibold))
            }
            Text(gauge.map { "\($0.percent) % contexto" } ?? SessionText.tokens(usage.total))
        }
        .font(Theme.chrome(12, level >= .warning ? .semibold : .regular))
        .monospacedDigit()
        .foregroundStyle(Theme.context(level))
        .lineLimit(1)
        .help(lines.joined(separator: "\n"))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(lines.joined(separator: ". "))
    }

    private func diff(_ git: GitInfo) -> some View {
        let added = Text(verbatim: "+\(git.added)").foregroundStyle(Theme.added)
        let deleted = Text(verbatim: "−\(git.deleted)").foregroundStyle(Theme.deleted)
        let files = Text(verbatim: "· \(git.files) \(git.files == 1 ? "fichero" : "ficheros")").foregroundStyle(Theme.tertiaryText)
        return Text("\(added) \(deleted) \(files)")
            .font(Theme.mono(12))
            .lineLimit(1)
            .accessibilityLabel(SessionText.diffSummary(added: git.added, deleted: git.deleted, files: git.files))
    }

    private func iconButton(
        _ symbol: String,
        label: String,
        help: String,
        isOn: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        ToolbarIconButton(symbol: symbol, label: label, help: help, isOn: isOn, action: action)
    }
}

/// Botón de icono de la barra superior: sin borde, con fondo al pasar el ratón.
struct ToolbarIconButton: View {
    let symbol: String
    let label: String
    let help: String
    var isOn = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13))
                .foregroundStyle(isOn ? Theme.text : Theme.tertiaryText)
                .frame(width: 30, height: 28)
                .contentShape(Rectangle())
                .hoverHighlight(isOn: isOn)
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityLabel(label)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// Botón `sidebar.left` que pliega y despliega la barra lateral (⌃⌘S).
struct SidebarToggleButton: View {
    let collapsed: Bool
    let action: () -> Void

    var body: some View {
        let title = collapsed ? "Mostrar barra lateral" : "Ocultar barra lateral"
        ToolbarIconButton(symbol: "sidebar.left", label: title, help: title + " ⌃⌘S", action: action)
    }
}
