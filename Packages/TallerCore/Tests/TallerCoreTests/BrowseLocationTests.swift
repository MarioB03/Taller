import Foundation
import Testing
@testable import TallerCore

@Suite("BrowseLocation")
struct BrowseLocationTests {
    let home = "/Users/ana"

    func dirs(_ set: Set<String>) -> (String) -> Bool { { set.contains($0) } }

    // MARK: Carpeta que existe

    @Test func subeAlPrimerAntecesorQueExiste() {
        #expect(BrowseLocation.nearestExisting("/Users/ana/a/b/c",
                                               isDirectory: dirs(["/Users/ana/a", "/Users/ana", "/"])) == "/Users/ana/a")
        #expect(BrowseLocation.nearestExisting("/Volumes/X/p", isDirectory: dirs(["/"])) == "/")
        #expect(BrowseLocation.nearestExisting("/Users/ana", isDirectory: dirs(["/Users/ana"])) == "/Users/ana")
    }

    // MARK: Carpeta inicial

    @Test func inicialPrefiereLaGuardada() {
        let result = BrowseLocation.initial(
            stored: "/Users/ana/Documents", legacyRoot: "/Users/ana/Otra", home: home,
            isDirectory: dirs(["/Users/ana/Documents", "/Users/ana/Otra"]))
        #expect(result == "/Users/ana/Documents")
    }

    @Test func inicialGuardadaBorradaSubeAlAntecesor() {
        let result = BrowseLocation.initial(
            stored: "/Users/ana/x/borrada", legacyRoot: nil, home: home,
            isDirectory: dirs(["/Users/ana/x", "/Users/ana", "/"]))
        #expect(result == "/Users/ana/x")
    }

    @Test func inicialMigraLaRaizAntigua() {
        let legacy = NSHomeDirectory() + "/Proyectos"
        let result = BrowseLocation.initial(stored: nil, legacyRoot: "~/Proyectos", home: home,
                                            isDirectory: dirs([legacy]))
        #expect(result == legacy)
    }

    @Test(arguments: [nil, "", "  "] as [String?])
    func inicialSinNadaEsDesarrolloOCasa(_ legacy: String?) {
        #expect(BrowseLocation.initial(stored: nil, legacyRoot: legacy, home: home,
                                       isDirectory: dirs(["/Users/ana/Desarrollo"])) == "/Users/ana/Desarrollo")
        #expect(BrowseLocation.initial(stored: "", legacyRoot: legacy, home: home, isDirectory: dirs([])) == home)
    }

    // MARK: Trozos

    @Test func trozosDentroDeCasa() {
        let crumbs = BrowseLocation.crumbs(for: "/Users/ana/Desarrollo/personal", home: home)
        #expect(crumbs.map(\.name) == ["~", "Desarrollo", "personal"])
        #expect(crumbs.map(\.path) == ["/Users/ana", "/Users/ana/Desarrollo", "/Users/ana/Desarrollo/personal"])
        #expect(crumbs.map(\.isRoot) == [true, false, false])
        #expect(BrowseLocation.crumbs(for: home, home: home).map(\.name) == ["~"])
        #expect(BrowseLocation.crumbs(for: home + "/", home: home).map(\.name) == ["~"])
    }

    @Test func trozosFueraDeCasaEmpiezanEnRaiz() {
        let crumbs = BrowseLocation.crumbs(for: "/Volumes/Disco/proy", home: home)
        #expect(crumbs.map(\.name) == ["/", "Volumes", "Disco", "proy"])
        #expect(crumbs.map(\.path) == ["/", "/Volumes", "/Volumes/Disco", "/Volumes/Disco/proy"])
        #expect(crumbs[0].isRoot && !crumbs[1].isRoot)
        #expect(BrowseLocation.crumbs(for: "/Users/ana2/x", home: home).first?.name == "/")
        #expect(BrowseLocation.crumbs(for: "/", home: home).map(\.name) == ["/"])
    }

    @Test func colapsaLosDelMedio() {
        let crumbs = BrowseLocation.crumbs(for: "/Users/ana/a/b/c/d", home: home)  // ~ a b c d
        #expect(BrowseLocation.collapse(crumbs, maxVisible: 4)
                == [.crumb(crumbs[0]), .ellipsis([crumbs[1], crumbs[2]]), .crumb(crumbs[3]), .crumb(crumbs[4])])
        let short = Array(crumbs.prefix(3))
        #expect(BrowseLocation.collapse(short, maxVisible: 4) == short.map { .crumb($0) })
        let exact = Array(crumbs.prefix(4))
        #expect(BrowseLocation.collapse(exact, maxVisible: 4) == exact.map { .crumb($0) })
    }

    // MARK: Guardado

    @Test func guardaYLeeDeDefaults() throws {
        let defaults = try #require(UserDefaults(suiteName: UUID().uuidString))
        let tmp = FileManager.default.temporaryDirectory.resolvingSymlinksInPath()
        BrowseLocation.save(tmp, defaults: defaults)
        #expect(BrowseLocation.current(defaults: defaults).path == tmp.path)
    }
}
