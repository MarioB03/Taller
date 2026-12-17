import Testing
@testable import TallerCore

@Suite struct AutomationAccessTests {
    @Test func respuestaDeMacOS() {
        #expect(AutomationAccess.availability(.status(0), remembered: nil) == .connected)
        #expect(AutomationAccess.availability(.status(-1744), remembered: nil) == .notConnected)
        #expect(AutomationAccess.availability(.status(-1743), remembered: nil) == .denied)
        #expect(AutomationAccess.availability(.status(-600), remembered: nil) == .notRunning)
        #expect(AutomationAccess.availability(.status(-1), remembered: nil) == .notConnected)
    }

    /// La respuesta de macOS manda sobre lo recordado.
    @Test func laRespuestaGanaALoRecordado() {
        #expect(AutomationAccess.availability(.status(-1743), remembered: .connected) == .denied)
        #expect(AutomationAccess.availability(.status(0), remembered: .denied) == .connected)
    }

    /// Spotify 1.3.13 no contesta a la comprobación: se usa lo último que se supo por un script.
    @Test func sinRespuestaSeUsaLoRecordado() {
        #expect(AutomationAccess.availability(.timedOut, remembered: .connected) == .connected)
        #expect(AutomationAccess.availability(.timedOut, remembered: .denied) == .denied)
        #expect(AutomationAccess.availability(.timedOut, remembered: nil) == .notConnected)
    }

    @Test func loQueEnsenaUnScript() {
        #expect(AutomationAccess.memory(afterScriptError: nil) == .connected)
        #expect(AutomationAccess.memory(afterScriptError: -1743) == .denied)
        // Otros fallos (app ocupada, cerrándose) no dicen nada del permiso.
        #expect(AutomationAccess.memory(afterScriptError: -609) == nil)
        #expect(AutomationAccess.memory(afterScriptError: -1712) == nil)
    }

    @Test func claveDeAjustesPorServicio() {
        #expect(MusicService.spotify.automationMemoryKey != MusicService.appleMusic.automationMemoryKey)
        #expect(AutomationMemory(rawValue: AutomationMemory.connected.rawValue) == .connected)
    }
}
