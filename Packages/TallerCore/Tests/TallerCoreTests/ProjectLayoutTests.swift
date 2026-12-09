import Foundation
import Testing
@testable import TallerCore

@Suite struct ProjectLayoutTests {
    private let a = UUID(), b = UUID(), c = UUID(), d = UUID()

    private func entry(_ id: UUID, _ key: String, _ rank: StatusRank = .idle) -> ProjectEntry {
        ProjectEntry(id: id, projectKey: key, rank: rank)
    }

    private func sections(_ entries: [ProjectEntry], pinned: Set<String> = [],
                          collapsed: Set<String> = []) -> [ProjectSection] {
        ProjectLayout.sections(entries, pinned: pinned, collapsed: collapsed)
    }

    @Test func agrupaPorProyectoEnOrdenDePrimeraAparicion() {
        let result = sections([entry(a, "r1"), entry(b, "r2"), entry(c, "r1")])
        #expect(result.map(\.key) == ["r1", "r2"])
        #expect(result[0].sessions == [a, c])
        #expect(result[1].sessions == [b])
        #expect(ProjectLayout.order(result) == [a, c, b])
    }

    @Test func fijadosPrimero() {
        let result = sections([entry(a, "r1"), entry(b, "r2"), entry(c, "r1")], pinned: ["r2"])
        #expect(result.map(\.key) == ["r2", "r1"])
        #expect(result[0].pinned && !result[1].pinned)
    }

    @Test func plegadoQuitaNumerosSalvoLasQueEsperan() {
        let result = sections([entry(a, "r1"), entry(b, "r2"), entry(c, "r1")], collapsed: ["r1"])
        #expect(result[0].collapsed)
        #expect(ProjectLayout.numbered(result, waiting: [c]) == [c, b])
    }

    @Test func alDejarDeEsperarPierdeElNumeroSinCorrerLasDemas() {
        let result = sections([entry(a, "r1"), entry(b, "r2"), entry(c, "r1")], collapsed: ["r1"])
        #expect(ProjectLayout.numbered(result, waiting: []) == [b])
    }

    @Test func todasEsperandoLaSeccionSigue() {
        let result = sections([entry(a, "r1", .waiting), entry(c, "r1", .waiting)], collapsed: ["r1"])
        #expect(result.count == 1)
        #expect(result[0].sessions == [a, c])
    }

    @Test func peorEstadoCuentaTodas() {
        let result = sections([entry(a, "r1", .idle), entry(c, "r1", .waiting), entry(b, "r2", .inactive)])
        #expect(result[0].worst == .waiting)
        #expect(result[1].worst == .inactive)
    }

    @Test func fijadoSinSesionesNoSaleYAlVolverSigueFijado() {
        #expect(sections([entry(a, "r1")], pinned: ["r9"]).map(\.key) == ["r1"])
        let result = sections([entry(a, "r1"), entry(b, "r9")], pinned: ["r9"])
        #expect(result.first?.key == "r9")
        #expect(result.first?.pinned == true)
    }

    @Test func moverSesionDentroDelProyecto() {
        let result = sections([entry(a, "r1"), entry(b, "r2"), entry(c, "r1")])
        #expect(ProjectLayout.moveSession(c, onto: a, sections: result) == [c, a, b])
        #expect(ProjectLayout.moveSession(a, onto: c, sections: result) == [c, a, b])
        #expect(ProjectLayout.moveSession(a, onto: a, sections: result) == nil)
    }

    @Test func moverSesionAOtroProyectoNoSePuede() {
        let result = sections([entry(a, "r1"), entry(b, "r2"), entry(c, "r1")])
        #expect(ProjectLayout.moveSession(a, onto: b, sections: result) == nil)
        #expect(ProjectLayout.sessionMarker(moving: a, onto: b, sections: result) == nil)
    }

    @Test func marcadorSigueLaDireccion() {
        let result = sections([entry(a, "r1"), entry(c, "r1"), entry(d, "r1")])
        #expect(ProjectLayout.sessionMarker(moving: d, onto: a, sections: result)
            == InsertionMarker(anchor: a, edge: .top))
        #expect(ProjectLayout.sessionMarker(moving: a, onto: d, sections: result)
            == InsertionMarker(anchor: d, edge: .bottom))
        #expect(ProjectLayout.sessionMarker(moving: a, onto: a, sections: result) == nil)
    }

    @Test func moverProyectoMueveTodasSusSesiones() {
        let result = sections([entry(a, "r1"), entry(b, "r2"), entry(c, "r1")])
        #expect(ProjectLayout.moveProject("r2", onto: "r1", sections: result) == [b, a, c])
        #expect(ProjectLayout.moveProject("r1", onto: "r2", sections: result) == [b, a, c])
        #expect(ProjectLayout.moveProject("r1", onto: "r1", sections: result) == nil)
    }

    @Test func moverProyectoEntreBloquesNoSePuede() {
        let result = sections([entry(a, "r1"), entry(b, "r2")], pinned: ["r2"])
        #expect(ProjectLayout.moveProject("r1", onto: "r2", sections: result) == nil)
        #expect(ProjectLayout.moveProject("r2", onto: "r1", sections: result) == nil)
    }

    @Test func titulosRepetidosLlevanNumero() {
        let e = UUID()
        let titles = ProjectLayout.rowTitles([
            (id: a, projectKey: "r1", customName: nil, branch: "develop", folder: "x"),
            (id: b, projectKey: "r1", customName: nil, branch: "develop", folder: "y"),
            (id: c, projectKey: "r1", customName: nil, branch: "develop", folder: "z"),
            (id: d, projectKey: "r2", customName: nil, branch: "develop", folder: "w"),
            (id: e, projectKey: "r1", customName: nil, branch: "main", folder: "v"),
        ])
        #expect(titles[a] == "develop")
        #expect(titles[b] == "develop · 2")
        #expect(titles[c] == "develop · 3")
        #expect(titles[d] == "develop")
        #expect(titles[e] == "main")
    }

    @Test func titulosUsanNombrePropioYSinGitLaCarpeta() {
        let titles = ProjectLayout.rowTitles([
            (id: a, projectKey: "r1", customName: "Mía", branch: "develop", folder: "x"),
            (id: b, projectKey: "r1", customName: nil, branch: nil, folder: "carpeta"),
        ])
        #expect(titles[a] == "Mía")
        #expect(titles[b] == "carpeta")
    }

    @Test func migraFijadosYColores() {
        let records = [
            SessionRecord(path: "/p/1", pinned: true, colorIndex: 2),
            SessionRecord(path: "/p/2", pinned: false, colorIndex: 3),
            SessionRecord(path: "/q/1", pinned: false, colorIndex: nil),
            SessionRecord(path: "/q/2", pinned: false, colorIndex: 4),
        ]
        let key: (SessionRecord) -> String = { $0.path.hasPrefix("/p") ? "p" : "q" }
        #expect(ProjectLayout.migratedPins(records, key: key) == ["p"])
        #expect(ProjectLayout.migratedColors(records, key: key) == ["p": 2, "q": 4])
    }

    @Test func terminalEsInactiva() {
        #expect(ProjectLayout.rank(.waiting(message: "x"), kind: .terminal) == .inactive)
        #expect(ProjectLayout.rank(.waiting(message: "x"), kind: .claude) == .waiting)
        #expect(ProjectLayout.rank(.working(since: Date(), activity: "x"), kind: .claude) == .working)
        #expect(ProjectLayout.rank(.idle(since: Date()), kind: .claude) == .idle)
        #expect(ProjectLayout.rank(.notStarted, kind: .claude) == .inactive)
        #expect(ProjectLayout.rank(.claudeExited, kind: .claude) == .inactive)
        #expect(StatusRank.waiting > StatusRank.working)
    }
}
