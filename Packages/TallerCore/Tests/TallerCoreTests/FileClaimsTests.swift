import Foundation
import Testing
@testable import TallerCore

@Suite struct FileClaimsTests {
    let a = UUID(), b = UUID(), c = UUID()

    @Test func mismaSesionNoChoca() {
        var f = FileClaims()
        #expect(f.claim("/r/x", by: a).isEmpty)
        #expect(f.claim("/r/x", by: a).isEmpty)
        #expect(f.clashes(for: a).isEmpty)
    }

    @Test func dosSesionesChocanYSeAvisaUnaVez() {
        var f = FileClaims()
        #expect(f.claim("/r/x", by: a).isEmpty)
        #expect(f.claim("/r/x", by: b) == [ClashNotice(session: b, clash: FileClash(path: "/r/x", other: a))])
        #expect(f.claim("/r/x", by: b).isEmpty)
        #expect(f.claim("/r/x", by: a).isEmpty)
        #expect(f.clashes(for: a) == [FileClash(path: "/r/x", other: b)])
        #expect(f.clashes(for: b) == [FileClash(path: "/r/x", other: a)])
    }

    @Test func tresSesiones() {
        var f = FileClaims()
        _ = f.claim("/r/x", by: a)
        _ = f.claim("/r/x", by: b)
        let notices = f.claim("/r/x", by: c)
        #expect(notices.count == 2)
        #expect(Set(notices.map(\.clash.other)) == [a, b])
        #expect(Set(f.clashes(for: c).map(\.other)) == [a, b])
        #expect(f.clashes(for: a).count == 2)
    }

    @Test func ficherosDistintosNoChocan() {
        var f = FileClaims()
        _ = f.claim("/r/x", by: a)
        #expect(f.claim("/r/y", by: b).isEmpty)
        #expect(f.clashes(for: a).isEmpty)
    }

    @Test func choquesOrdenadosPorRuta() {
        var f = FileClaims()
        _ = f.claim("/r/b", by: a)
        _ = f.claim("/r/a", by: a)
        _ = f.claim("/r/b", by: b)
        _ = f.claim("/r/a", by: b)
        #expect(f.clashes(for: a).map(\.path) == ["/r/a", "/r/b"])
    }

    @Test func gitSueltaSoloLoVistoYSoloDeEsaSesion() {
        var f = FileClaims()
        _ = f.claim("/r/x", by: a)
        _ = f.claim("/r/nuevo", by: a)
        _ = f.claim("/r/x", by: b)
        f.gitChanged(["/r/x"], for: a)
        f.gitChanged([], for: a)            // commit: x ya no sale; "nuevo" nunca salió
        #expect(f.clashes(for: b).isEmpty)  // a soltó x
        _ = f.claim("/r/nuevo", by: b)
        #expect(f.clashes(for: b) == [FileClash(path: "/r/nuevo", other: a)])
    }

    @Test func gitDeOtraSesionNoSuelta() {
        var f = FileClaims()
        _ = f.claim("/r/x", by: a)
        _ = f.claim("/r/x", by: b)
        f.gitChanged(["/r/x"], for: b)
        f.gitChanged([], for: b)
        // b soltó x; a lo sigue teniendo.
        _ = f.claim("/r/x", by: c)
        #expect(f.clashes(for: c) == [FileClash(path: "/r/x", other: a)])
    }

    @Test func releaseYAvisoOtraVez() {
        var f = FileClaims()
        _ = f.claim("/r/x", by: a)
        _ = f.claim("/r/x", by: b)
        f.release(a)
        #expect(f.clashes(for: b).isEmpty)
        #expect(f.claim("/r/x", by: a) == [ClashNotice(session: a, clash: FileClash(path: "/r/x", other: b))])
        #expect(f.clashes(for: b).count == 1)
    }
}
