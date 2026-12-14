import Foundation

/// Un atajo de teclado para la hoja de atajos (⌘/): qué hace y con qué teclas.
public struct ShortcutItem: Equatable, Sendable {
    public let title: String
    public let keys: String

    public init(title: String, keys: String) {
        self.title = title
        self.keys = keys
    }
}

public struct ShortcutGroup: Equatable, Sendable {
    public let title: String
    public let items: [ShortcutItem]

    public init(title: String, items: [ShortcutItem]) {
        self.title = title
        self.items = items
    }
}

/// Lista única de atajos. Los menús de `TallerApp.swift` siguen declarando los suyos
/// (SwiftUI lo exige); un test evita que dos entradas compartan teclas.
public enum KeyboardShortcutCatalog {
    public static let groups: [ShortcutGroup] = [
        ShortcutGroup(title: "Sesiones", items: [
            ShortcutItem(title: "Nueva sesión…", keys: "⌘N"),
            ShortcutItem(title: "Cerrar sesión", keys: "⌘W"),
            ShortcutItem(title: "Ir a sesión…", keys: "⌘K"),
            ShortcutItem(title: "Sesión 1 a 9", keys: "⌘1 … ⌘9"),
            ShortcutItem(title: "Siguiente que espera respuesta", keys: "⌘⇧A"),
            ShortcutItem(title: "Retomar conversación…", keys: "⌘⇧R"),
        ]),
        ShortcutGroup(title: "Ventana", items: [
            ShortcutItem(title: "Ocultar o mostrar barra lateral", keys: "⌃⌘S"),
            ShortcutItem(title: "Dividir pantalla", keys: "⌘D"),
            ShortcutItem(title: "Panel izquierdo / derecho", keys: "⌘[ ⌘]"),
            ShortcutItem(title: "Panel izquierdo / derecho (flechas)", keys: "⌘⌥← ⌘⌥→"),
            ShortcutItem(title: "Mostrar u ocultar cambios", keys: "⌘⇧D"),
            ShortcutItem(title: "Mostrar u ocultar shell", keys: "⌘J"),
            ShortcutItem(title: "Estadísticas", keys: "⌘⇧U"),
        ]),
        ShortcutGroup(title: "Terminal", items: [
            ShortcutItem(title: "Buscar…", keys: "⌘F"),
            ShortcutItem(title: "Buscar más arriba", keys: "⌘G"),
            ShortcutItem(title: "Buscar más abajo", keys: "⌘⇧G"),
            ShortcutItem(title: "Aumentar texto", keys: "⌘+"),
            ShortcutItem(title: "Reducir texto", keys: "⌘−"),
            ShortcutItem(title: "Tamaño real", keys: "⌘0"),
            ShortcutItem(title: "Ver una ruta en el panel", keys: "⌘-clic"),
            ShortcutItem(title: "Abrir una ruta en el editor", keys: "⌘⌥-clic"),
            ShortcutItem(title: "Pegar imagen", keys: "⌘V"),
        ]),
        ShortcutGroup(title: "Ayuda", items: [
            ShortcutItem(title: "Atajos de teclado", keys: "⌘/"),
            ShortcutItem(title: "Ajustes", keys: "⌘,"),
        ]),
    ]
}

/// Límites del ancho de la barra lateral.
/// Ancho del visor de ficheros (se arrastra su borde izquierdo).
public enum FileViewerWidth {
    public static let minimum = 300.0
    public static let maximum = 1200.0
    public static let standard = 480.0

    public static func clamped(_ width: Double) -> Double {
        min(max(width, minimum), maximum)
    }
}

public enum SidebarWidth {
    public static let minimum = 220.0
    public static let maximum = 420.0
    public static let standard = 272.0

    public static func clamped(_ width: Double) -> Double {
        min(max(width, minimum), maximum)
    }
}
