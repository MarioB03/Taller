import Foundation
import Testing
@testable import TallerCore

@Suite struct FilePreviewTests {
    @Test func textoSePartePorLineasSinCR() {
        #expect(FilePreview.classify(Data("a\r\nb\nc".utf8)) == .text(["a", "b", "c"]))
    }

    @Test func vacioEsTextoDeUnaLinea() {
        #expect(FilePreview.classify(Data()) == .text([""]))
    }

    @Test func byteNuloEsBinario() {
        #expect(FilePreview.classify(Data([0x41, 0x00, 0x42])) == .binary)
    }

    @Test func noUTF8EsBinario() {
        #expect(FilePreview.classify(Data([0xFF, 0xFE, 0x41])) == .binary)
    }

    @Test func demasiadoGrande() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("visor-\(UUID().uuidString).txt")
        try Data(count: FilePreview.maxBytes + 1).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        #expect(FilePreview.load(path: url.path) == .tooLarge(bytes: FilePreview.maxBytes + 1))
    }

    @Test func ficheroDeTextoSeLee() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("visor-\(UUID().uuidString).txt")
        try Data("hola\nmundo".utf8).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        #expect(FilePreview.load(path: url.path) == .text(["hola", "mundo"]))
    }

    @Test func enlaceAFicheroGrandeEsDemasiadoGrande() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("visor-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let big = dir.appendingPathComponent("grande.log")
        try Data(count: FilePreview.maxBytes + 10).write(to: big)
        let link = dir.appendingPathComponent("enlace.log")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: big)
        #expect(FilePreview.load(path: link.path) == .tooLarge(bytes: FilePreview.maxBytes + 10))
    }

    @Test func enlaceAFicheroPequenoSeLee() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("visor-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("a.txt")
        try Data("hola".utf8).write(to: file)
        let link = dir.appendingPathComponent("b.txt")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: file)
        #expect(FilePreview.load(path: link.path) == .text(["hola"]))
    }

    @Test(arguments: ["/dev/zero", "/dev/urandom", "/tmp"])
    func loQueNoEsFicheroRegularEsIlegible(path: String) {
        #expect(FilePreview.load(path: path) == .unreadable)
    }

    @Test func lineaLargaSeRecortaAlPintar() {
        let long = String(repeating: "x", count: FilePreview.maxDisplayedLineLength + 5)
        let shown = FilePreview.displayLine(long)
        #expect(shown.count == FilePreview.maxDisplayedLineLength + 1)
        #expect(shown.hasSuffix("…"))
        #expect(FilePreview.displayLine("corta") == "corta")
    }

    @Test func inexistenteEsIlegible() {
        #expect(FilePreview.load(path: "/no/existe/x.txt") == .unreadable)
    }

    @Test func lineaObjetivoSeAcota() {
        #expect(FilePreview.targetLine(900, lineCount: 40) == 40)
        #expect(FilePreview.targetLine(0, lineCount: 40) == 1)
        #expect(FilePreview.targetLine(nil, lineCount: 40) == nil)
        #expect(FilePreview.targetLine(3, lineCount: 0) == nil)
    }

    @Test func rutaVisible() {
        #expect(FilePreview.displayPath("/p/repo/Sources/A.swift", base: "/p/repo") == "Sources/A.swift")
        #expect(FilePreview.displayPath("/p/repo", base: "/p/repo") == ".")
        #expect(FilePreview.displayPath("/p/repository/x", base: "/p/repo") == "/p/repository/x")
        #expect(FilePreview.displayPath(NSHomeDirectory() + "/x", base: nil) == "~/x")
    }

    @Test func ordenCarpetasPrimeroSinMayusculas() {
        let e = { (n: String, d: Bool) in DirectoryEntry(name: n, path: "/r/" + n, isDirectory: d) }
        let sorted = DirectoryListing.sorted([e("b.txt", false), e("Zeta", true), e(".env", false), e("alfa", true), e("A.md", false)])
        #expect(sorted.map(\.name) == ["alfa", "Zeta", ".env", "A.md", "b.txt"])
    }

    @Test func listadoIncluyeOcultosYMarcaCarpetas() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("visor-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root.appendingPathComponent("sub"), withIntermediateDirectories: true)
        try Data().write(to: root.appendingPathComponent(".env"))
        defer { try? FileManager.default.removeItem(at: root) }
        let entries = try DirectoryListing.entries(atPath: root.path)
        #expect(entries.map(\.name) == ["sub", ".env"])
        #expect(entries.first?.isDirectory == true)
        #expect(entries.first?.path == root.path + "/sub")
    }

    @Test func carpetaIlegibleLanza() {
        #expect(throws: (any Error).self) { try DirectoryListing.entries(atPath: "/no/existe") }
    }
}
