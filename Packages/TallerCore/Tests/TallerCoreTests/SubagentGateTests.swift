import Foundation
import Testing
@testable import TallerCore

@Suite struct SubagentGateTests {
    /// Pasos de una sesión: `s` empieza un subagente, `x` acaba uno, `f` el principal termina un
    /// turno (de trabajando a reposo), `S` un `Stop` sin esa transición (`settle`). Devuelve lo que
    /// dice cada paso: si toca avisar (o, en `x`, si queda un aviso pendiente).
    private func run(_ steps: String, gate: inout SubagentGate) -> [Bool] {
        steps.compactMap { step -> Bool? in
            switch step {
            case "s": gate.started(); return nil
            case "x": return gate.stopped()
            case "f": return gate.mainFinished()
            case "S": return gate.settle()
            default: return nil
            }
        }
    }

    private func run(_ steps: String) -> [Bool] {
        var gate = SubagentGate()
        return run(steps, gate: &gate)
    }

    @Test func sinSubagentesElFinAvisaAlMomento() {
        #expect(run("f") == [true])
    }

    @Test func conSubagentesEnMarchaElFinSeRetiene() {
        var gate = SubagentGate()
        #expect(run("ssf", gate: &gate) == [false])
        #expect(gate.finishOwed)
        #expect(gate.running == 2)
    }

    /// Orden habitual: cada subagente que acaba despierta al principal, que cierra con `Stop`;
    /// solo avisa el turno tras el último, y una vez.
    @Test func soloAvisaElTurnoTrasElUltimoSubagente() {
        // lanza dos y cierra; acaba uno; recoge; acaba el último; recoge (avisa); no se repite
        #expect(run("ssfxfxfS") == [false, false, false, true, true, false])
    }

    /// El turno final del principal no pasa por trabajando (solo texto): lo da `settle` en su `Stop`.
    @Test func settleDaElAvisoPendienteSinSubagentes() {
        #expect(run("sfSxSS") == [false, false, true, true, false])
    }

    /// Subagente en primer plano: empieza y acaba dentro del turno; el `Stop` avisa normal.
    @Test func subagenteEnPrimerPlanoNoRetieneNada() {
        #expect(run("sxf") == [false, true])
    }

    @Test func unSubagentStopDeMasNoBajaDeCero() {
        var gate = SubagentGate()
        #expect(run("xf", gate: &gate) == [false, true])
        #expect(gate.running == 0)
    }

    @Test func resetOlvidaSubagentesYAvisoPendiente() {
        var gate = SubagentGate()
        _ = run("sf", gate: &gate)
        gate.reset()
        #expect(gate == SubagentGate())
        #expect(run("f", gate: &gate) == [true])
    }
}
