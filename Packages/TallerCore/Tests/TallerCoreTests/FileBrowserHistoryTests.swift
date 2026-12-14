import Testing
@testable import TallerCore

@Suite struct FileBrowserHistoryTests {
    @Test func irYVolver() {
        var h = FileBrowserHistory()
        h.reset(to: .directory(path: "/r"))
        h.go(to: .file(path: "/r/a.txt", line: nil))
        h.goBack()
        #expect(h.current == .directory(path: "/r"))
        #expect(!h.canGoBack)
    }

    @Test func subirDesdeFicheroVaASuCarpetaYAtrasVuelveAlFichero() {
        var h = FileBrowserHistory()
        h.reset(to: .file(path: "/r/s/a.swift", line: 4))
        h.goUp()
        #expect(h.current == .directory(path: "/r/s"))
        h.goUp()
        #expect(h.current == .directory(path: "/r"))
        h.goBack()
        h.goBack()
        #expect(h.current == .file(path: "/r/s/a.swift", line: 4))
        #expect(!h.canGoBack)
    }

    @Test func irAlMismoSitioNoApila() {
        var h = FileBrowserHistory()
        h.reset(to: .directory(path: "/r"))
        h.go(to: .directory(path: "/r"))
        #expect(!h.canGoBack)
    }

    @Test func raizNoSube() {
        var h = FileBrowserHistory()
        h.reset(to: .directory(path: "/"))
        #expect(!h.canGoUp)
        h.goUp()
        #expect(h.current == .directory(path: "/"))
    }

    @Test func resetBorraElHistorial() {
        var h = FileBrowserHistory()
        h.reset(to: .directory(path: "/r"))
        h.go(to: .directory(path: "/r/s"))
        h.reset(to: .directory(path: "/x"))
        #expect(!h.canGoBack)
        #expect(h.current == .directory(path: "/x"))
    }

    @Test func sinNadaNoSeMueve() {
        var h = FileBrowserHistory()
        #expect(!h.canGoUp)
        #expect(!h.canGoBack)
        h.goUp()
        h.goBack()
        #expect(h.current == nil)
    }

    @Test func subirDesdeFicheroEnLaRaiz() {
        var h = FileBrowserHistory()
        h.reset(to: .file(path: "/a.txt", line: nil))
        h.goUp()
        #expect(h.current == .directory(path: "/"))
    }
}
