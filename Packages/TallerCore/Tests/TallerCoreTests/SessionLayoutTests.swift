import Foundation
import Testing
@testable import TallerCore

@Suite struct SessionLayoutTests {
    let a = UUID(), b = UUID(), c = UUID(), d = UUID()
    var order: [UUID] { [a, b, c, d] }
    let now = Date(timeIntervalSince1970: 1_000)

    // MARK: nextWaiting

    @Test func siguienteEsperandoDaLaVueltaYNoDevuelveLaActual() {
        #expect(SessionLayout.nextWaiting(after: b, order: order, waiting: [a, d]) == d)
        #expect(SessionLayout.nextWaiting(after: d, order: order, waiting: [a, d]) == a)
        #expect(SessionLayout.nextWaiting(after: a, order: order, waiting: [a]) == nil)
        #expect(SessionLayout.nextWaiting(after: a, order: order, waiting: []) == nil)
    }

    @Test func siguienteEsperandoSinActualEmpiezaPorElPrincipio() {
        #expect(SessionLayout.nextWaiting(after: nil, order: order, waiting: [c, d]) == c)
        #expect(SessionLayout.nextWaiting(after: UUID(), order: order, waiting: [c]) == c)
        #expect(SessionLayout.nextWaiting(after: nil, order: [], waiting: [a]) == nil)
    }

    // MARK: splitWidths

    @Test func anchosDivididosPorDefectoMitadYMitad() {
        let w = SessionLayout.splitWidths(total: 1001, fraction: 0.5, minimum: 320)
        #expect(w.left == 500)
        #expect(w.right == 500)
    }

    @Test func anchosDivididosAcotanLaFraccionAlMinimo() {
        let derecha = SessionLayout.splitWidths(total: 1001, fraction: 0.8, minimum: 320)
        #expect(derecha.left == 680)
        #expect(derecha.right == 320)
        let izquierda = SessionLayout.splitWidths(total: 1001, fraction: 0.1, minimum: 320)
        #expect(izquierda.left == 320)
        #expect(izquierda.right == 680)
    }

    @Test func anchosDivididosConPocoSitioSonMitadYMitad() {
        let w = SessionLayout.splitWidths(total: 601, fraction: 0.8, minimum: 320)
        #expect(w.left == 300)
        #expect(w.right == 300)
    }

    @Test func anchosDivididosSumanElTotalMenosElSeparador() {
        for total in [0.0, 1, 2, 600, 641, 642, 999.5, 1001, 1920] as [CGFloat] {
            for fraction in [0.0, 0.3, 0.5, 0.77, 1] {
                let w = SessionLayout.splitWidths(total: total, fraction: fraction, minimum: 320)
                #expect(w.left + w.right == max(0, total - 1))
                #expect(w.left >= 0 && w.right >= 0)
            }
        }
    }

    // MARK: splitDrop

    func drop(_ dragged: UUID, _ side: PaneSide, selected: UUID?, secondary: UUID? = nil,
              isSplit: Bool = false, order: [UUID], waiting: Set<UUID> = []) -> [UUID]? {
        SessionLayout.splitDrop(dragged: dragged, side: side, selected: selected, secondary: secondary,
                                isSplit: isSplit, order: order, waiting: waiting)
            .map { [$0.primary, $0.secondary] }
    }

    @Test func dividirSinPantallaDivididaConOtraSesion() {
        #expect(drop(b, .right, selected: a, order: [a, b, c]) == [a, b])
        #expect(drop(b, .left, selected: a, order: [a, b, c]) == [b, a])
    }

    @Test func dividirConLaQueYaSeVe() {
        #expect(drop(a, .left, selected: a, order: [a, b, c], waiting: [c]) == [a, c])
        #expect(drop(a, .right, selected: a, order: [a, b, c], waiting: [c]) == [c, a])
    }

    @Test func sustituirConPantallaDividida() {
        #expect(drop(c, .right, selected: a, secondary: b, isSplit: true, order: [a, b, c]) == [a, c])
        #expect(drop(c, .left, selected: a, secondary: b, isSplit: true, order: [a, b, c]) == [c, b])
    }

    @Test func intercambiarSiYaEstaEnLaOtraMitad() {
        #expect(drop(b, .left, selected: a, secondary: b, isSplit: true, order: [a, b, c]) == [b, a])
        #expect(drop(a, .right, selected: a, secondary: b, isSplit: true, order: [a, b, c]) == [b, a])
    }

    @Test func mismaMitadNoCambia() {
        #expect(drop(a, .left, selected: a, secondary: b, isSplit: true, order: [a, b, c]) == [a, b])
        #expect(drop(b, .right, selected: a, secondary: b, isSplit: true, order: [a, b, c]) == [a, b])
    }

    @Test func divididaConSeleccionadaIgualASecundariaSeTrataComoSinDividir() {
        let r = drop(c, .right, selected: a, secondary: a, isSplit: true, order: [a, b, c])
        #expect(r == [a, c])
        #expect(r?[0] != r?[1])
    }

    @Test func divididaSinSecundariaSeTrataComoSinDividir() {
        let r = drop(c, .left, selected: a, secondary: nil, isSplit: true, order: [a, b, c])
        #expect(r == [c, a])
        #expect(r?[0] != r?[1])
    }

    @Test func soltadaQueNoEstaEnElOrdenNuncaRepiteIdEnLosPaneles() {
        let fuera = UUID()
        for side in [PaneSide.left, .right] {
            for r in [
                drop(fuera, side, selected: a, order: [a, b]),
                drop(fuera, side, selected: a, secondary: b, isSplit: true, order: [a, b]),
                drop(fuera, side, selected: nil, order: [a, b]),
            ] {
                if let r { #expect(r[0] != r[1]) }
            }
        }
    }

    @Test func unaSolaSesionNoDivide() {
        #expect(drop(a, .left, selected: a, order: [a]) == nil)
        #expect(drop(a, .right, selected: nil, order: [a]) == nil)
    }

    // MARK: secondary

    @Test func secundariaEsLaPrimeraEsperandoDistintaDeLaSeleccionada() {
        #expect(SessionLayout.secondary(order: order, selected: b, waiting: [b, d, c]) == c)
    }

    @Test func secundariaSinEsperandoEsLaSiguienteEnOrden() {
        #expect(SessionLayout.secondary(order: order, selected: b, waiting: []) == c)
    }

    @Test func secundariaDaLaVueltaAlFinal() {
        #expect(SessionLayout.secondary(order: order, selected: d, waiting: []) == a)
    }

    @Test func secundariaIgnoraQueLaSeleccionadaEspere() {
        #expect(SessionLayout.secondary(order: order, selected: a, waiting: [a]) == b)
    }

    @Test func secundariaNilConUnaSolaSesion() {
        #expect(SessionLayout.secondary(order: [a], selected: a, waiting: [a]) == nil)
        #expect(SessionLayout.secondary(order: [], selected: nil, waiting: []) == nil)
    }

    @Test func secundariaSinSeleccionEsLaPrimera() {
        #expect(SessionLayout.secondary(order: order, selected: nil, waiting: []) == a)
    }

    // MARK: secondaryAfterSelecting

    @Test func seleccionarOtraConservaLaSecundaria() {
        let s = SessionLayout.secondaryAfterSelecting(
            c, previousSelected: a, currentSecondary: b, order: order, waiting: [])
        #expect(s == b)
    }

    @Test func seleccionarLaSecundariaIntercambiaPaneles() {
        let s = SessionLayout.secondaryAfterSelecting(
            b, previousSelected: a, currentSecondary: b, order: order, waiting: [d])
        #expect(s == a)
    }

    @Test func seleccionarLaSecundariaSinAnteriorEligeOtra() {
        let s = SessionLayout.secondaryAfterSelecting(
            b, previousSelected: nil, currentSecondary: b, order: order, waiting: [d])
        #expect(s == d)
    }

    @Test func anteriorYaQuitadaEligeOtra() {
        let s = SessionLayout.secondaryAfterSelecting(
            b, previousSelected: UUID(), currentSecondary: b, order: order, waiting: [])
        #expect(s == c)
    }

    // MARK: selectionAfterRemoving

    @Test func quitarOtraNoCambiaLaSeleccion() {
        #expect(SessionLayout.selectionAfterRemoving(c, from: order, selected: a) == a)
    }

    @Test func quitarLaSeleccionadaPasaALaSiguiente() {
        #expect(SessionLayout.selectionAfterRemoving(b, from: order, selected: b) == c)
    }

    @Test func quitarLaUltimaSeleccionadaPasaALaAnterior() {
        #expect(SessionLayout.selectionAfterRemoving(d, from: order, selected: d) == c)
    }

    @Test func quitarLaUnicaDejaSinSeleccion() {
        #expect(SessionLayout.selectionAfterRemoving(a, from: [a], selected: a) == nil)
    }

    // MARK: partition

    @Test func particionSoloEsperandoVaAAtencionYConservaOrden() {
        let statuses: [(UUID, SessionStatus)] = [
            (a, .idle(since: now)),
            (b, .waiting(message: "permiso")),
            (c, .working(since: now, activity: "Pensando")),
            (d, .waiting(message: "pregunta")),
        ]
        let (attention, others) = SessionLayout.partition(statuses) { $0.1 }
        #expect(attention.map(\.0) == [b, d])
        #expect(others.map(\.0) == [a, c])
    }

    // MARK: closeNeedsConfirmation

    @Test func cerrarPideConfirmacionSoloTrabajando() {
        #expect(SessionLayout.closeNeedsConfirmation(.working(since: now, activity: "x")))
        #expect(!SessionLayout.closeNeedsConfirmation(.idle(since: now)))
        #expect(!SessionLayout.closeNeedsConfirmation(.waiting(message: "m")))
        #expect(!SessionLayout.closeNeedsConfirmation(.notStarted))
        #expect(!SessionLayout.closeNeedsConfirmation(.claudeExited))
    }

    // MARK: closeCommand (⌘W)

    @Test func cmdWCierraSesionSoloSiLaVentanaPrincipalEsLaClave() {
        #expect(SessionLayout.closeCommand(mainVisible: true, keyIsMain: true, hasKeyWindow: true) == .closeSession)
    }

    @Test func cmdWCierraOtraVentanaClave() {
        // Ajustes delante con la principal visible o cerrada.
        #expect(SessionLayout.closeCommand(mainVisible: true, keyIsMain: false, hasKeyWindow: true) == .closeKeyWindow)
        #expect(SessionLayout.closeCommand(mainVisible: false, keyIsMain: false, hasKeyWindow: true) == .closeKeyWindow)
    }

    @Test func cmdWNoHaceNadaSinVentanaOConLaPrincipalOculta() {
        #expect(SessionLayout.closeCommand(mainVisible: false, keyIsMain: false, hasKeyWindow: false) == .nothing)
        #expect(SessionLayout.closeCommand(mainVisible: true, keyIsMain: false, hasKeyWindow: false) == .nothing)
        // Clave pero no visible (minimizada o cerrando): nunca se cierra una sesión.
        #expect(SessionLayout.closeCommand(mainVisible: false, keyIsMain: true, hasKeyWindow: true) == .nothing)
    }

    // MARK: statusAfterLaunch / launchesClaude

    @Test func estadoTrasLanzar() {
        #expect(SessionLayout.statusAfterLaunch(launchesClaude: true, now: now) == .idle(since: now))
        #expect(SessionLayout.statusAfterLaunch(launchesClaude: false, now: now) == .claudeExited)
    }

    @Test func launchesClaudeSegunModoYRegistro() {
        let off = SessionRecord(path: "/r", claudeWasRunning: false)
        let on = SessionRecord(path: "/r", claudeWasRunning: true)
        #expect(LaunchCommand.launchesClaude(record: off, mode: .fresh))
        #expect(!LaunchCommand.launchesClaude(record: off, mode: .restore))
        #expect(LaunchCommand.launchesClaude(record: on, mode: .restore))
    }

    // MARK: SessionEnd

    @Test func sessionEndCierraClaude() {
        let event = HookEvent.parse(event: "SessionEnd", payload: Data(#"{"reason":"other"}"#.utf8))
        #expect(event == .processExited)
        let s = SessionStatus.working(since: now, activity: "x").reduce(event!, now: now)
        #expect(s == .claudeExited)
    }
}
