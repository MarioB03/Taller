import Testing
@testable import TallerCore

@Suite struct KeyboardShortcutsTests {
    let todas = KeyboardShortcutCatalog.groups.flatMap(\.items)

    @Test func atajosSinDuplicados() {
        let teclas = todas.map(\.keys)
        #expect(Set(teclas).count == teclas.count)
    }

    @Test func cuatroGruposConContenido() {
        let grupos = KeyboardShortcutCatalog.groups
        #expect(grupos.map(\.title) == ["Sesiones", "Ventana", "Terminal", "Ayuda"])
        #expect(grupos.allSatisfy { !$0.items.isEmpty })
    }

    @Test func incluyePlegarYAtajos() {
        let teclas = todas.map(\.keys)
        #expect(teclas.contains("⌃⌘S"))
        #expect(teclas.contains("⌘/"))
    }

    @Test func buscarArribaYAbajoCoincidenConElMenu() {
        #expect(todas.contains(ShortcutItem(title: "Buscar más arriba", keys: "⌘G")))
        #expect(todas.contains(ShortcutItem(title: "Buscar más abajo", keys: "⌘⇧G")))
    }

    @Test func anchoSeLimita() {
        #expect(SidebarWidth.clamped(100) == 220)
        #expect(SidebarWidth.clamped(500) == 420)
        #expect(SidebarWidth.clamped(300) == 300)
    }
}
