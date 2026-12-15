import Foundation
import Testing
@testable import TallerCore

@Suite struct NotificationRuleTests {
    private let t = Date(timeIntervalSinceReferenceDate: 1_000_000)
    private var idle: SessionStatus { .idle(since: t) }
    private var working: SessionStatus { .working(since: t, activity: "Pensando") }
    private func rule(_ old: SessionStatus, _ new: SessionStatus, active: Bool = false, visible: Bool = false, enabled: Bool = true) -> NotificationKind? {
        NotificationRule.shouldNotify(old: old, new: new, appIsActive: active, isVisible: visible, enabled: enabled)
    }

    @Test func entrarEnEsperaAvisaConElMensaje() {
        #expect(rule(working, .waiting(message: "Permiso")) == .waiting(message: "Permiso"))
        #expect(rule(idle, .waiting(message: "x")) == .waiting(message: "x"))
    }

    @Test func esperaAEsperaNoAvisa() {
        #expect(rule(.waiting(message: "a"), .waiting(message: "b")) == nil)
    }

    @Test func trabajandoAIdleAvisaTerminado() {
        #expect(rule(working, idle) == .finished)
    }

    @Test func teclaEnEsperaYLuegoStopAvisaTerminado() {
        let afterKey = SessionStatus.waiting(message: "m").keypress(now: t)
        let afterStop = afterKey.reduce(.stop, now: t.addingTimeInterval(30))
        #expect(rule(afterKey, afterStop) == .finished)
    }

    @Test func otrasTransicionesNoAvisan() {
        #expect(rule(.notStarted, idle) == nil)
        #expect(rule(idle, working) == nil)
        #expect(rule(working, .claudeExited) == nil)
        #expect(rule(.waiting(message: "a"), working) == nil)
        #expect(rule(.waiting(message: "a"), idle) == nil)
    }

    /// Esperando → tecla (pasa a trabajando sin caducidad) → Stop: avisa "Ha terminado".
    @Test func stopTrasResponderConUnaTeclaAvisaTerminado() {
        let waiting = SessionStatus.waiting(message: "Permiso")
        let afterKey = waiting.keypress(now: t)
        let afterStop = afterKey.reduce(.stop, now: t.addingTimeInterval(30))
        #expect(rule(afterKey, afterStop) == .finished)
    }

    @Test func desactivadoNoAvisa() {
        #expect(rule(working, idle, enabled: false) == nil)
    }

    @Test func soloAvisaSiAppInactivaOSesionNoVisible() {
        #expect(rule(working, idle, active: true, visible: true) == nil)
        #expect(rule(working, idle, active: true, visible: false) == .finished)
        #expect(rule(working, idle, active: false, visible: true) == .finished)
        #expect(rule(working, idle, active: false, visible: false) == .finished)
    }
}

@Suite struct NotificationRuleSubagentTests {
    private let t = Date(timeIntervalSinceReferenceDate: 1_000_000)

    @Test func finRetenidoNoAvisaPeroLaEsperaSi() {
        let working = SessionStatus.working(since: t, activity: "Pensando")
        #expect(NotificationRule.shouldNotify(old: working, new: .idle(since: t), appIsActive: false,
                                              isVisible: false, enabled: true, holdFinish: true) == nil)
        #expect(NotificationRule.shouldNotify(old: working, new: .waiting(message: "p"), appIsActive: false,
                                              isVisible: false, enabled: true, holdFinish: true) == .waiting(message: "p"))
    }

    @Test func isFinishSoloDeTrabajandoAReposo() {
        let working = SessionStatus.working(since: t, activity: "x")
        #expect(NotificationRule.isFinish(old: working, new: .idle(since: t)))
        #expect(!NotificationRule.isFinish(old: .idle(since: t), new: .idle(since: t)))
        #expect(!NotificationRule.isFinish(old: working, new: .waiting(message: "m")))
    }

    @Test func finDiferidoRespetaVisibilidadYAjuste() {
        #expect(NotificationRule.deferredFinish(appIsActive: false, isVisible: true, enabled: true) == .finished)
        #expect(NotificationRule.deferredFinish(appIsActive: true, isVisible: true, enabled: true) == nil)
        #expect(NotificationRule.deferredFinish(appIsActive: false, isVisible: false, enabled: false) == nil)
    }
}
