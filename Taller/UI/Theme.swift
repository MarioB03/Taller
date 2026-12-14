import AppKit
import SwiftUI
import TallerCore

/// Colores, tipos y medidas de la opción A de los bocetos. Cada color tiene versión oscura (la
/// de los bocetos) y clara; se resuelve según la apariencia de la ventana (ajuste Apariencia).
enum Theme {
    // MARK: Apariencia

    /// Clave de UserDefaults del ajuste Apariencia.
    static let appearanceKey = "appearance"

    enum Appearance: String, CaseIterable, Identifiable {
        case dark, light, system
        var id: String { rawValue }

        var title: String {
            switch self {
            case .dark: "Oscura"
            case .light: "Clara"
            case .system: "La del sistema"
            }
        }

        static var current: Appearance {
            UserDefaults.standard.string(forKey: appearanceKey).flatMap(Appearance.init) ?? .dark
        }

        /// `nil` sigue al sistema.
        var nsAppearance: NSAppearance? {
            switch self {
            case .dark: NSAppearance(named: .darkAqua)
            case .light: NSAppearance(named: .aqua)
            case .system: nil
            }
        }
    }

    /// Aplica el ajuste a toda la app (ventana principal, Ajustes, menús contextuales). Se hace
    /// con `NSApp.appearance` y no con `preferredColorScheme`, que no vuelve bien a "la del
    /// sistema" sin reiniciar la ventana.
    @MainActor static func applyAppearance() {
        let wanted = Appearance.current.nsAppearance
        if NSApp.appearance?.name != wanted?.name { NSApp.appearance = wanted }
    }

    // MARK: Superficies

    static let background = Color(dark: 0x0E0F11, light: 0xFBFBFC)
    static let sidebar = Color(dark: 0x131417, light: 0xF2F3F5)
    static let border = Color(dark: 0x23252A, light: 0xDCDEE2)
    static let paneHeaderBorder = Color(dark: 0x1C1E22, light: 0xE6E7EA)
    static let controlBorder = Color(dark: 0x2A2D33, light: 0xD1D4D9)
    static let searchBackground = Color(dark: 0x18191D, light: 0xFFFFFF)
    static let footerButtonBackground = Color(dark: 0x1B1D21, light: 0xE9EBEE)
    static let chipBackground = Color(dark: 0x17191D, light: 0xECEEF1)
    /// Selección plana y neutra, como la de las barras laterales de macOS (sin borde).
    static let selectedRow = Color(dark: 0xFFFFFF, light: 0x000000).opacity(0.09)
    /// Sesión seleccionada en la barra lateral (fila o cabecera de su proyecto plegado): el acento.
    static let sidebarSelectedRow = accent.opacity(0.18)
    /// La sesión del panel derecho de la pantalla dividida: el mismo acento, más tenue.
    static let secondarySelectedRow = accent.opacity(0.08)
    static let selectedRowBorder = Color(dark: 0x30456B, light: 0xA8BFE8)
    /// Fondo al pasar el ratón por filas y botones sin marco.
    static let hoverFill = Color(dark: 0xFFFFFF, light: 0x000000).opacity(0.05)
    /// Relleno de campos y botones discretos (sin borde).
    static let quietFill = Color(dark: 0xFFFFFF, light: 0x000000).opacity(0.06)

    // MARK: Texto

    static let text = Color(dark: 0xE8E9EB, light: 0x1C1D20)
    static let secondaryText = Color(dark: 0x9DA0A7, light: 0x575A61)
    static let tertiaryText = Color(dark: 0x8D9098, light: 0x63666D)
    static let mutedText = Color(dark: 0x7D8088, light: 0x6F727A)
    static let branchText = Color(dark: 0xB4B7BD, light: 0x45484F)
    static let iconText = Color(dark: 0xC9CCD1, light: 0x35383E)

    // MARK: Acentos

    static let accent = Color(dark: 0x4D7CC9, light: 0x3B68BA)
    static let accentText = Color(dark: 0x8FB4FF, light: 0x2B57A8)
    static let added = Color(dark: 0x62D394, light: 0x1D7F49)
    static let deleted = Color(dark: 0xF08A84, light: 0xB8362E)
    static let attentionTitle = Color(dark: 0xF2C98A, light: 0x8A5A06)
    static let attentionBadge = Color(dark: 0x3A2E17, light: 0xF5E5C4)

    /// Color del contexto según lo lleno que está (50 / 70 / 85 %).
    static func context(_ level: ContextGauge.Level) -> Color {
        switch level {
        case .normal: tertiaryText
        case .notice: Color(dark: 0xE8D27A, light: 0x7A6A08)
        case .warning: Color(dark: 0xF2A65A, light: 0xA65A06)
        case .critical: deleted
        }
    }

    // MARK: ⌘K

    static let scrim = Color(dark: 0x050608, light: 0x1C1D20).opacity(0.45)
    static let paletteBackground = Color(dark: 0x17181C, light: 0xFFFFFF)
    static let paletteBorder = Color(dark: 0x2F3238, light: 0xD1D4D9)
    static let paletteDivider = Color(dark: 0x26282D, light: 0xE6E7EA)
    static let paletteHighlight = Color(dark: 0x22252B, light: 0xEDF0F4)

    // MARK: Estadísticas

    /// Tarjetas de la ventana de Estadísticas: sin borde, un escalón sobre el fondo.
    static let card = sidebar
    static let cardDivider = paneHeaderBorder
    static let barTrack = footerButtonBackground
    /// Heatmaps, de "sin uso" a "máximo" (6 tonos de azul, como el boceto).
    static let heatScale: [Color] = [
        Color(dark: 0x17191D, light: 0xEBEDF0), Color(dark: 0x1B2B46, light: 0xC9D9F5),
        Color(dark: 0x24406E, light: 0x9DBBEC), Color(dark: 0x3360A6, light: 0x6C97DD),
        Color(dark: 0x4D7CC9, light: 0x3B68BA), Color(dark: 0x8FB4FF, light: 0x24478A),
    ]
    static let statsCacheWrite = Color(dark: 0x2A4778, light: 0xA8BFE8)
    static let statsOutput = Color(dark: 0x4D7CC9, light: 0x3B68BA)
    static let statsInput = Color(dark: 0xB7CEFF, light: 0x1C3A73)
    static let statsToolBar = Color(dark: 0x24406E, light: 0xC9D9F5)
    static let modelPalette: [Color] = [
        Color(dark: 0xB7CEFF, light: 0x2B57A8), Color(dark: 0x4D7CC9, light: 0x6C97DD),
        Color(dark: 0xF2C98A, light: 0xD58A12), Color(dark: 0x8FDCCB, light: 0x1D6656),
        Color(dark: 0xC3A8F5, light: 0x5B3E94), Color(dark: 0xF0A3B5, light: 0x8E2D46),
    ]

    // MARK: Movimiento

    /// Curvas de toda la app, para que todo se mueva igual. Con *Reducir movimiento* no se anima
    /// nada: en las vistas, `.motion(_:value:)` y `withMotion(_:_:)`; fuera de ellas,
    /// `Motion.allowed(_:)`.
    enum Motion {
        /// Fondo al pasar el ratón.
        static let hover = Animation.easeOut(duration: 0.12)
        /// Cambios pequeños: estado de una fila, foco de un panel, color.
        static let quick = Animation.easeInOut(duration: 0.16)
        /// Filas que entran, salen o se reordenan.
        static let list = Animation.spring(duration: 0.26, bounce: 0.06)
        /// Paneles que se abren o se pliegan (barra lateral, panel de cambios).
        static let panel = Animation.spring(duration: 0.3, bounce: 0.04)
        /// Paletas y hojas: entran con un poco de rebote.
        static let pop = Animation.spring(duration: 0.24, bounce: 0.16)
        /// Barras y números que crecen.
        static let grow = Animation.spring(duration: 0.55, bounce: 0.08)

        /// Ajuste del sistema, para código que no está en una vista (acciones, menús).
        @MainActor static var reduced: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

        @MainActor static func allowed(_ animation: Animation) -> Animation? {
            reduced ? nil : animation
        }
    }

    // MARK: Medidas

    static let toolbarHeight: CGFloat = 52
    /// Radio de las paletas y hojas flotantes.
    static let cardRadius: CGFloat = 14
    /// Radio de filas y resaltados dentro de ellas.
    static let rowRadius: CGFloat = 8
    static let paneHeaderHeight: CGFloat = 34
    static let focusLineHeight: CGFloat = 2
    /// Hueco para los botones de la ventana sobre la barra lateral.
    static let trafficLightsHeight: CGFloat = 44
    /// Margen izquierdo de la barra superior con la barra lateral plegada: deja sitio a los
    /// botones de la ventana.
    static let trafficLightsWidth: CGFloat = 78
    /// Zona de arrastre del borde derecho de la barra lateral.
    static let sidebarHandleWidth: CGFloat = 6

    // MARK: Tipos

    /// Tipo de la interfaz: la del sistema (cercana a Inter).
    static func chrome(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight)
    }

    /// Monoespaciada para ramas y atajos: JetBrains Mono si está instalada, si no SF Mono.
    static func mono(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        if hasJetBrainsMono {
            return .custom("JetBrains Mono", size: size).weight(weight)
        }
        return .system(size: size, weight: weight, design: .monospaced)
    }

    private static let hasJetBrainsMono = NSFont(name: "JetBrainsMono-Regular", size: 12) != nil

    /// La misma monoespaciada que `mono(_:)`, para AppKit (el visor de ficheros).
    static func monoNSFont(_ size: CGFloat) -> NSFont {
        NSFont(name: "JetBrainsMono-Regular", size: size) ?? .monospacedSystemFont(ofSize: size, weight: .regular)
    }

    // MARK: Iconos de repo

    struct AvatarColors {
        let background: Color
        let foreground: Color
    }

    /// Seis pares fijos; `RepoAvatar.paletteIndex` elige uno por nombre.
    static let avatarPalette: [AvatarColors] = [
        AvatarColors(background: Color(dark: 0x1D2B45, light: 0xDCE6FA), foreground: Color(dark: 0x9CBCFF, light: 0x2C4F94)),
        AvatarColors(background: Color(dark: 0x173330, light: 0xD5EFE9), foreground: Color(dark: 0x8FDCCB, light: 0x1D6656)),
        AvatarColors(background: Color(dark: 0x2C2140, light: 0xE8DFF8), foreground: Color(dark: 0xC3A8F5, light: 0x5B3E94)),
        AvatarColors(background: Color(dark: 0x33281A, light: 0xF6E8CF), foreground: Color(dark: 0xF2C98A, light: 0x7E5308)),
        AvatarColors(background: Color(dark: 0x3A1E26, light: 0xF8DDE4), foreground: Color(dark: 0xF0A3B5, light: 0x8E2D46)),
        AvatarColors(background: Color(dark: 0x1B2E1F, light: 0xDCF0E0), foreground: Color(dark: 0x9AD9A6, light: 0x2A6A37)),
    ]

    /// Nombre de cada tono de `avatarPalette`, en el mismo orden (menú Color).
    static let avatarColorNames = ["Azul", "Turquesa", "Violeta", "Ámbar", "Rosa", "Verde"]

    /// Colores del avatar: el elegido para la sesión o, sin elegir (`nil`), uno por nombre.
    static func avatar(for name: String, colorIndex: Int?) -> AvatarColors {
        if let colorIndex, avatarPalette.indices.contains(colorIndex) {
            return avatarPalette[colorIndex]
        }
        return avatarPalette[RepoAvatar.paletteIndex(name) % avatarPalette.count]
    }

    // MARK: Estados

    struct StatusStyle {
        let dot: Color
        let pillBackground: Color
        let pillForeground: Color
        let activity: Color
    }

    static func style(for status: SessionStatus) -> StatusStyle {
        switch status {
        case .working:
            StatusStyle(dot: Color(dark: 0x62D394, light: 0x23A35E), pillBackground: Color(dark: 0x142A1E, light: 0xDDF2E5),
                        pillForeground: Color(dark: 0x8FE3B3, light: 0x17693D), activity: secondaryText)
        case .waiting:
            StatusStyle(dot: Color(dark: 0xF2B65A, light: 0xD58A12), pillBackground: Color(dark: 0x33281A, light: 0xF6E8CF),
                        pillForeground: Color(dark: 0xF2C98A, light: 0x7E5308), activity: attentionTitle)
        case .idle:
            StatusStyle(dot: Color(dark: 0x6B6E75, light: 0x8F9299), pillBackground: Color(dark: 0x202227, light: 0xE9EBEE),
                        pillForeground: branchText, activity: secondaryText)
        case .notStarted, .claudeExited:
            StatusStyle(dot: Color(dark: 0x45484F, light: 0xB3B6BC), pillBackground: Color(dark: 0x202227, light: 0xE9EBEE),
                        pillForeground: tertiaryText, activity: mutedText)
        }
    }
}

extension Color {
    /// Color sRGB a partir de `0xRRGGBB`.
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: 1
        )
    }

    /// Color que cambia con la apariencia: `dark` en oscuro, `light` en claro.
    init(dark: UInt32, light: UInt32) {
        self.init(nsColor: NSColor(dark: dark, light: light))
    }

    /// Color sRGB a partir de un `RGB` de TallerCore.
    init(_ rgb: RGB) {
        self.init(.sRGB, red: rgb.r, green: rgb.g, blue: rgb.b, opacity: 1)
    }
}

extension NSColor {
    /// sRGB a partir de `0xRRGGBB`.
    convenience init(hex: UInt32) {
        self.init(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }

    /// Color dinámico: se resuelve con la apariencia de la vista donde se dibuja.
    convenience init(dark: UInt32, light: UInt32) {
        let darkColor = NSColor(hex: dark)
        let lightColor = NSColor(hex: light)
        self.init(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? darkColor : lightColor
        }
    }
}

/// Icono cuadrado con las iniciales del repo.
struct RepoAvatarView: View {
    let name: String
    var size: CGFloat = 30
    /// Color elegido para la sesión; `nil` lo elige por nombre.
    var colorIndex: Int? = nil

    var body: some View {
        let colors = Theme.avatar(for: name, colorIndex: colorIndex)
        Text(RepoAvatar.initials(name))
            .font(Theme.mono(size * 0.37, .semibold))
            .foregroundStyle(colors.foreground)
            .frame(width: size, height: size)
            .background(colors.background, in: RoundedRectangle(cornerRadius: size * 0.27, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// Icono de una sesión: el avatar del repo o, en una terminal, el símbolo `terminal` con los
/// mismos colores (el de la sesión se aplica al icono). En la barra, la barra superior, las
/// cabeceras de panel, la capa de dividir y ⌘K.
struct SessionAvatarView: View {
    let name: String
    let kind: SessionKind
    var size: CGFloat = 30
    /// Color elegido para la sesión; `nil` lo elige por nombre.
    var colorIndex: Int? = nil

    var body: some View {
        switch kind {
        case .claude:
            RepoAvatarView(name: name, size: size, colorIndex: colorIndex)
        case .terminal:
            let colors = Theme.avatar(for: name, colorIndex: colorIndex)
            Image(systemName: "terminal")
                .font(.system(size: size * 0.5, weight: .semibold))
                .foregroundStyle(colors.foreground)
                .frame(width: size, height: size)
                .background(colors.background, in: RoundedRectangle(cornerRadius: size * 0.27, style: .continuous))
                .accessibilityHidden(true)
        }
    }
}

/// Punto de estado de 6 pt.
struct StatusDot: View {
    let color: Color

    var body: some View {
        Circle().fill(color).frame(width: 6, height: 6).accessibilityHidden(true)
    }
}

/// Estado de la barra superior: punto y texto, sin cápsula de color.
struct StatusPill: View {
    let status: SessionStatus
    /// Una terminal dice "Terminal" en lugar del estado de Claude Code.
    var kind: SessionKind = .claude

    var body: some View {
        let style = Theme.style(for: status)
        HStack(spacing: 6) {
            StatusDot(color: style.dot)
            Text(SessionText.stateLabel(status, kind: kind))
        }
        .font(Theme.chrome(12))
        .foregroundStyle(isWaiting ? Theme.attentionTitle : Theme.secondaryText)
    }

    private var isWaiting: Bool {
        if case .waiting = status { return true }
        return false
    }
}

/// Fondo translúcido nativo de macOS (el de las barras laterales de Finder o Xcode).
struct VisualEffectBackground: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .sidebar

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = .behindWindow
        view.state = .followsWindowActiveState
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {
        view.material = material
    }
}

/// Triángulo de plegar y desplegar: gira un cuarto de vuelta en lugar de cambiar de icono.
struct DisclosureChevron: View {
    let expanded: Bool
    var size: CGFloat = 8
    var weight: Font.Weight = .bold

    var body: some View {
        Image(systemName: "chevron.right")
            .font(.system(size: size, weight: weight))
            .rotationEffect(.degrees(expanded ? 90 : 0))
            .motion(Theme.Motion.list, value: expanded)
            .accessibilityHidden(true)
    }
}

/// Fondo que aparece al pasar el ratón; para botones y filas sin marco.
struct HoverHighlight: ViewModifier {
    var cornerRadius: CGFloat = 6
    var isOn = false
    @State private var hovering = false

    func body(content: Content) -> some View {
        content
            .background(fill, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .motion(Theme.Motion.hover, value: hovering)
            .onHover { hovering = $0 }
    }

    private var fill: Color {
        if isOn { return Theme.selectedRow }
        return hovering ? Theme.hoverFill : .clear
    }
}

extension View {
    func hoverHighlight(cornerRadius: CGFloat = 6, isOn: Bool = false) -> some View {
        modifier(HoverHighlight(cornerRadius: cornerRadius, isOn: isOn))
    }

    /// `.animation(_:value:)` que respeta *Reducir movimiento*.
    func motion<V: Equatable>(_ animation: Animation, value: V) -> some View {
        modifier(MotionModifier(animation: animation, value: value))
    }

    /// Marco de las paletas y hojas flotantes (⌘K, ⌘N, atajos): fondo translúcido sobre el
    /// color de siempre, borde fino y dos sombras (una cercana y otra amplia) para que flote.
    /// Al aparecer crece un poco desde arriba.
    func floatingCard() -> some View {
        modifier(FloatingCard())
    }
}

private struct MotionModifier<V: Equatable>: ViewModifier {
    let animation: Animation
    let value: V
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.animation(reduceMotion ? nil : animation, value: value)
    }
}

private struct FloatingCard: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
        content
            .background(Theme.paletteBackground.opacity(0.86), in: shape)
            .background(.ultraThinMaterial, in: shape)
            .clipShape(shape)
            .overlay(shape.strokeBorder(Theme.paletteBorder))
            .overlay(alignment: .top) {
                // Brillo de 1 pt en el canto superior, como el cristal de las hojas de macOS.
                shape.strokeBorder(
                    LinearGradient(colors: [.white.opacity(0.08), .clear], startPoint: .top, endPoint: .center),
                    lineWidth: 1
                )
                .allowsHitTesting(false)
            }
            .shadow(color: .black.opacity(0.18), radius: 3, y: 1)
            .shadow(color: .black.opacity(0.35), radius: 28, y: 16)
            .scaleEffect(shown || reduceMotion ? 1 : 0.96, anchor: .top)
            .opacity(shown || reduceMotion ? 1 : 0)
            .onAppear {
                withAnimation(reduceMotion ? nil : Theme.Motion.pop) { shown = true }
            }
    }
}

/// `withAnimation` que respeta *Reducir movimiento* (ajuste del sistema).
@MainActor func withMotion<Result>(_ animation: Animation, _ body: () throws -> Result) rethrows -> Result {
    try withAnimation(Theme.Motion.allowed(animation), body)
}
