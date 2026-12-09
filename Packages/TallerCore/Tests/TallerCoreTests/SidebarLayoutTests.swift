import Foundation
import Testing
@testable import TallerCore

@Suite struct SidebarLayoutTests {
    let a = UUID(), b = UUID(), c = UUID(), d = UUID(), e = UUID(), f = UUID()

    func entry(_ id: UUID, _ repo: String?, pinned: Bool = false) -> SidebarEntry {
        SidebarEntry(id: id, pinned: pinned, repoKey: repo)
    }

    func row(_ id: UUID, in rows: [SidebarRow]) -> SidebarRow? {
        rows.first { $0.id == id }
    }

    // MARK: rows

    @Test func sinGitNadaSeAnida() {
        let rows = SidebarLayout.rows([entry(a, nil), entry(b, nil), entry(c, nil)], collapsed: [])
        #expect(rows.map(\.id) == [a, b, c])
        #expect(rows.allSatisfy { !$0.isChild && $0.groupKey == nil && $0.childCount == 0 })
    }

    @Test func lasDelMismoRepoCuelganDeLaPrimera() {
        let rows = SidebarLayout.rows(
            [entry(a, "r1"), entry(b, "r2"), entry(c, "r1"), entry(d, "r1")], collapsed: [])
        #expect(rows.map(\.id) == [a, c, d, b])
        #expect(row(c, in: rows)?.isChild == true)
        #expect(row(d, in: rows)?.isChild == true)
        #expect(row(a, in: rows)?.isChild == false)
        #expect(row(a, in: rows)?.childCount == 2)
        #expect(row(a, in: rows)?.groupKey == "r1")
        #expect(row(c, in: rows)?.groupKey == "r1")
        #expect(row(b, in: rows)?.groupKey == nil)
        #expect(row(b, in: rows)?.childCount == 0)
    }

    @Test func fijadasVanPrimeroYNoSeAnidanConLasDelOtroBloque() {
        let rows = SidebarLayout.rows([entry(a, "r1"), entry(b, "r1", pinned: true)], collapsed: [])
        #expect(rows.map(\.id) == [b, a])
        #expect(row(b, in: rows)?.block == .pinned)
        #expect(row(a, in: rows)?.block == .others)
        #expect(rows.allSatisfy { !$0.isChild && $0.groupKey == nil })
    }

    @Test func plegarOcultaHijasYLasQuitaDeLosNumeros() {
        let rows = SidebarLayout.rows(
            [entry(a, "r1"), entry(b, "r2"), entry(c, "r1"), entry(d, "r1")], collapsed: ["r1"])
        #expect(rows.map(\.id) == [a, c, d, b])
        #expect(row(c, in: rows)?.isHidden == true)
        #expect(row(d, in: rows)?.isHidden == true)
        #expect(row(a, in: rows)?.isHidden == false)
        #expect(SidebarLayout.numbered(rows) == [a, b])
    }

    @Test func alCerrarLaMadreLaSiguienteEsCabeza() {
        let rows = SidebarLayout.rows([entry(c, "r1"), entry(d, "r1")], collapsed: [])
        #expect(row(c, in: rows)?.isChild == false)
        #expect(row(c, in: rows)?.childCount == 1)
        #expect(row(d, in: rows)?.isChild == true)

        let sola = SidebarLayout.rows([entry(c, "r1")], collapsed: ["r1"])
        #expect(sola.map(\.id) == [c])
        #expect(sola[0].groupKey == nil)
        #expect(sola[0].isChild == false)
        #expect(sola[0].isHidden == false)
        #expect(sola[0].childCount == 0)
    }

    @Test func ordenarSegunLaBarraNoCambiaLaBarra() {
        let entries = [entry(a, "r1"), entry(b, "r2"), entry(c, "r1", pinned: true),
                       entry(d, "r1"), entry(e, nil), entry(f, "r2")]
        let rows = SidebarLayout.rows(entries, collapsed: ["r2"])
        let byId = Dictionary(uniqueKeysWithValues: entries.map { ($0.id, $0) })
        let reordered = rows.map { byId[$0.id]! }
        #expect(SidebarLayout.rows(reordered, collapsed: ["r2"]) == rows)
    }

    // MARK: numbered y displayRows

    @Test func losNumerosNoCambianAlEsperar() {
        let rows = SidebarLayout.rows([entry(a, nil), entry(b, nil)], collapsed: [])
        let shown = SidebarLayout.displayRows(rows, block: .others, waiting: [a])
        #expect(shown.map(\.id) == [b])
        #expect(SidebarLayout.numbered(rows) == [a, b])
    }

    @Test func displayRowsSoloPintaSuBloque() {
        let rows = SidebarLayout.rows([entry(a, nil, pinned: true), entry(b, nil)], collapsed: [])
        #expect(SidebarLayout.displayRows(rows, block: .pinned, waiting: []).map(\.id) == [a])
        #expect(SidebarLayout.displayRows(rows, block: .others, waiting: []).map(\.id) == [b])
    }

    @Test func madreEnEsperaLaPrimeraHijaHaceDeCabeza() {
        let rows = SidebarLayout.rows([entry(a, "r1"), entry(c, "r1"), entry(d, "r1")], collapsed: [])
        let shown = SidebarLayout.displayRows(rows, block: .others, waiting: [a])
        #expect(shown.map(\.id) == [c, d])
        #expect(shown[0].isChild == false)
        #expect(shown[0].childCount == 1)
        #expect(shown[0].groupKey == "r1")
        #expect(shown[1].isChild == true)
    }

    @Test func madreEnEsperaYGrupoPlegadoMuestraLaCabezaConElResto() {
        let rows = SidebarLayout.rows([entry(a, "r1"), entry(c, "r1"), entry(d, "r1")], collapsed: ["r1"])
        let shown = SidebarLayout.displayRows(rows, block: .others, waiting: [a])
        #expect(shown.map(\.id) == [c])
        #expect(shown[0].childCount == 1)
        #expect(shown[0].isHidden == false)
        #expect(shown[0].isChild == false)
    }

    @Test func madreEnEsperaConUnaSolaHijaLaDejaSuelta() {
        let rows = SidebarLayout.rows([entry(a, "r1"), entry(c, "r1")], collapsed: [])
        let shown = SidebarLayout.displayRows(rows, block: .others, waiting: [a])
        #expect(shown.map(\.id) == [c])
        #expect(shown[0].groupKey == nil)
        #expect(shown[0].childCount == 0)
        #expect(shown[0].isChild == false)
    }

    // MARK: reorder

    @Test func arrastrarCabezaMueveElGrupo() {
        let rows = SidebarLayout.rows([entry(a, "r1"), entry(c, "r1"), entry(b, "r2")], collapsed: [])
        #expect(SidebarLayout.reorder(moving: b, onto: a, rows: rows) == [b, a, c])
        #expect(SidebarLayout.reorder(moving: a, onto: b, rows: rows) == [b, a, c])
    }

    @Test func arrastrarCabezaPlegadaLlevaLasHijasOcultas() {
        let rows = SidebarLayout.rows([entry(a, "r1"), entry(c, "r1"), entry(b, nil)], collapsed: ["r1"])
        #expect(SidebarLayout.reorder(moving: a, onto: b, rows: rows) == [b, a, c])
    }

    @Test func arrastrarHijaDentroDeSuGrupo() {
        let rows = SidebarLayout.rows([entry(a, "r1"), entry(c, "r1"), entry(d, "r1")], collapsed: [])
        #expect(SidebarLayout.reorder(moving: d, onto: c, rows: rows) == [a, d, c])
        #expect(SidebarLayout.reorder(moving: c, onto: a, rows: rows) == [c, a, d])
        #expect(SidebarLayout.reorder(moving: c, onto: d, rows: rows) == [a, d, c])
    }

    @Test func hijaFueraDeSuGrupoNoSeMueve() {
        let rows = SidebarLayout.rows([entry(a, "r1"), entry(c, "r1"), entry(b, "r2")], collapsed: [])
        #expect(SidebarLayout.reorder(moving: c, onto: b, rows: rows) == nil)
    }

    @Test func entreBloquesNoSeMueve() {
        let rows = SidebarLayout.rows([entry(a, nil, pinned: true), entry(b, nil)], collapsed: [])
        #expect(SidebarLayout.reorder(moving: a, onto: b, rows: rows) == nil)
        #expect(SidebarLayout.reorder(moving: b, onto: a, rows: rows) == nil)
    }

    @Test func sobreSiMismaNoSeMueve() {
        let rows = SidebarLayout.rows([entry(a, "r1"), entry(c, "r1")], collapsed: [])
        #expect(SidebarLayout.reorder(moving: a, onto: a, rows: rows) == nil)
        #expect(SidebarLayout.reorder(moving: a, onto: c, rows: rows) == nil)
        #expect(SidebarLayout.reorder(moving: UUID(), onto: a, rows: rows) == nil)
    }

    @Test func sueltaSobreHijaVaAntesODespuesDelGrupo() {
        let rows = SidebarLayout.rows([entry(b, "r2"), entry(a, "r1"), entry(c, "r1")], collapsed: [])
        #expect(SidebarLayout.reorder(moving: b, onto: c, rows: rows) == [a, c, b])
    }

    @Test func reordenarConservaElOtroBloque() {
        let rows = SidebarLayout.rows(
            [entry(e, nil, pinned: true), entry(a, nil), entry(b, nil), entry(f, nil, pinned: true)],
            collapsed: [])
        #expect(SidebarLayout.reorder(moving: b, onto: a, rows: rows) == [e, f, b, a])
    }

    // MARK: insertionMarker

    @Test func lineaArribaAlSubir() {
        let rows = SidebarLayout.rows([entry(a, nil), entry(b, nil), entry(c, nil)], collapsed: [])
        #expect(SidebarLayout.insertionMarker(moving: c, onto: a, rows: rows)
                == InsertionMarker(anchor: a, edge: .top))
    }

    @Test func lineaAbajoAlBajar() {
        let rows = SidebarLayout.rows([entry(a, nil), entry(b, nil), entry(c, nil)], collapsed: [])
        #expect(SidebarLayout.insertionMarker(moving: a, onto: c, rows: rows)
                == InsertionMarker(anchor: c, edge: .bottom))
    }

    @Test func lineaEnElLimiteDelGrupoAlMoverUnaMadre() {
        let subiendo = SidebarLayout.rows([entry(a, "r1"), entry(c, "r1"), entry(b, "r2")], collapsed: [])
        #expect(SidebarLayout.insertionMarker(moving: b, onto: c, rows: subiendo)
                == InsertionMarker(anchor: a, edge: .top))

        let bajando = SidebarLayout.rows([entry(b, "r2"), entry(a, "r1"), entry(c, "r1")], collapsed: [])
        #expect(SidebarLayout.insertionMarker(moving: b, onto: a, rows: bajando)
                == InsertionMarker(anchor: c, edge: .bottom))

        // Grupo plegado: c está oculta, la línea va bajo la última fila visible (a).
        let plegado = SidebarLayout.rows([entry(b, "r2"), entry(a, "r1"), entry(c, "r1")], collapsed: ["r1"])
        #expect(SidebarLayout.insertionMarker(moving: b, onto: a, rows: plegado)
                == InsertionMarker(anchor: a, edge: .bottom))
    }

    @Test func lineaEntreHermanasAlMoverUnaHija() {
        let rows = SidebarLayout.rows([entry(a, "r1"), entry(c, "r1"), entry(d, "r1")], collapsed: [])
        #expect(SidebarLayout.insertionMarker(moving: d, onto: c, rows: rows)
                == InsertionMarker(anchor: c, edge: .top))
        #expect(SidebarLayout.insertionMarker(moving: c, onto: d, rows: rows)
                == InsertionMarker(anchor: d, edge: .bottom))
    }

    @Test func sinLineaDondeNoSeMueve() {
        // Hija fuera de su grupo.
        let grupo = SidebarLayout.rows([entry(a, "r1"), entry(c, "r1"), entry(b, "r2")], collapsed: [])
        #expect(SidebarLayout.insertionMarker(moving: c, onto: b, rows: grupo) == nil)
        // Otro bloque.
        let bloques = SidebarLayout.rows([entry(a, nil, pinned: true), entry(b, nil)], collapsed: [])
        #expect(SidebarLayout.insertionMarker(moving: a, onto: b, rows: bloques) == nil)
        #expect(SidebarLayout.insertionMarker(moving: b, onto: a, rows: bloques) == nil)
        // Misma fila, su propio grupo o una fila desconocida.
        let mismo = SidebarLayout.rows([entry(a, "r1"), entry(c, "r1")], collapsed: [])
        #expect(SidebarLayout.insertionMarker(moving: a, onto: a, rows: mismo) == nil)
        #expect(SidebarLayout.insertionMarker(moving: a, onto: c, rows: mismo) == nil)
        #expect(SidebarLayout.insertionMarker(moving: UUID(), onto: a, rows: mismo) == nil)
    }

    // MARK: ordered

    @Test func ordenaComoLaBarraConOcultasIncluidas() {
        // Registro [A(r1), B(r2), C(r1)] → barra A, C, B; C oculta con r1 plegado.
        let rows = SidebarLayout.rows([entry(a, "r1"), entry(b, "r2"), entry(c, "r1")], collapsed: ["r1"])
        #expect(SidebarLayout.ordered([a, b, c], rows: rows, id: { $0 }) == [a, c, b])
    }

    @Test func ordenaFijadasPrimero() {
        let rows = SidebarLayout.rows([entry(a, nil), entry(b, nil, pinned: true)], collapsed: [])
        #expect(SidebarLayout.ordered([a, b], rows: rows, id: { $0 }) == [b, a])
    }

    @Test func sinFilaVanAlFinalEnSuOrden() {
        let rows = SidebarLayout.rows([entry(b, nil), entry(a, nil)], collapsed: [])
        #expect(SidebarLayout.ordered([d, a, c, b], rows: rows, id: { $0 }) == [b, a, d, c])
    }
}
