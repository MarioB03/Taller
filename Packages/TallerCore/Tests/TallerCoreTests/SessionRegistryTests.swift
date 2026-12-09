import Foundation
import Testing
@testable import TallerCore

@Suite struct SessionRegistryTests {
    @Test func addNormalizaBarraFinalYNoDuplica() {
        var reg = SessionRegistry()
        let a = reg.add(path: "/tmp/repo-a/")
        let b = reg.add(path: "/tmp/repo-a")
        #expect(a.isNew)
        #expect(!b.isNew)
        #expect(a.record.id == b.record.id)
        #expect(reg.records.count == 1)
        #expect(reg.records[0].path == "/tmp/repo-a")
    }

    @Test func addUnificaTmpYPrivateTmp() {
        var reg = SessionRegistry()
        let a = reg.add(path: "/tmp")
        let b = reg.add(path: "/private/tmp")
        #expect(a.isNew)
        #expect(!b.isNew)
        #expect(reg.records.count == 1)
    }

    @Test func addIgnoraMayusculasSoloSiElVolumenNoLasDistingue() throws {
        let base = FileManager.default.temporaryDirectory
            .appendingPathComponent("taller-case-\(UUID().uuidString)")
        let dir = base.appendingPathComponent("Repo")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: base) }
        var reg = SessionRegistry()
        reg.add(path: dir.path)
        let other = base.appendingPathComponent("repo").path
        let r = reg.add(path: other)
        #expect(r.isNew == SessionRegistry.volumeIsCaseSensitive(at: base.path))
    }

    /// Carpeta real y un symlink a ella en un directorio temporal nuevo.
    private func makeFolderAndLink() throws -> (base: URL, real: URL, link: URL) {
        let base = FileManager.default.temporaryDirectory
            .appendingPathComponent("taller-link-\(UUID().uuidString)")
        let real = base.appendingPathComponent("repo-real")
        try FileManager.default.createDirectory(at: real, withIntermediateDirectories: true)
        let link = base.appendingPathComponent("atajo")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: real)
        return (base, real, link)
    }

    @Test func symlinkAUnaCarpetaAbiertaSeleccionaEsaSesion() throws {
        let (base, real, link) = try makeFolderAndLink()
        defer { try? FileManager.default.removeItem(at: base) }
        var reg = SessionRegistry()
        let a = reg.add(path: real.path)
        let b = reg.add(path: link.path)
        #expect(a.isNew)
        #expect(!b.isNew)
        #expect(b.record.id == a.record.id)
        #expect(reg.records.count == 1)
    }

    @Test func sesionNuevaDesdeSymlinkConservaElNombreDelSymlink() throws {
        let (base, real, link) = try makeFolderAndLink()
        defer { try? FileManager.default.removeItem(at: base) }
        var reg = SessionRegistry()
        let r = reg.add(path: link.path + "/")
        #expect(r.isNew)
        #expect(r.record.path == link.standardizedFileURL.path)
        #expect((r.record.path as NSString).lastPathComponent == "atajo")
        // Y la carpeta real ya no crea otra sesión.
        #expect(!reg.add(path: real.path).isNew)
    }

    @Test func registrosCargadosSeComparanResueltos() throws {
        let (base, real, link) = try makeFolderAndLink()
        defer { try? FileManager.default.removeItem(at: base) }
        let url = base.appendingPathComponent("sessions.json")
        var reg = SessionRegistry()
        reg.add(path: link.path)
        try reg.save(to: url)
        var loaded = SessionRegistry.load(from: url)
        #expect(loaded.records.first?.path.hasSuffix("/atajo") == true)
        #expect(!loaded.add(path: real.path).isNew)
        #expect(loaded.records.count == 1)
    }

    @Test func volumenDesconocidoSeTrataSinDistinguirMayusculas() {
        #expect(!SessionRegistry.volumeIsCaseSensitive(at: "/no/existe/\(UUID().uuidString)"))
    }

    @Test func addMantieLaRaiz() {
        var reg = SessionRegistry()
        #expect(reg.add(path: "/").record.path == "/")
    }

    @Test func addExpandeTilde() {
        var reg = SessionRegistry()
        let p = reg.add(path: "~/x").record.path
        #expect(p == NSHomeDirectory() + "/x")
    }

    @Test func removeQuitaElRegistro() {
        var reg = SessionRegistry()
        let a = reg.add(path: "/tmp/a").record
        reg.remove(id: a.id)
        #expect(reg.records.isEmpty)
    }

    @Test func updateModificaYIgnoraIdDesconocido() {
        var reg = SessionRegistry()
        let a = reg.add(path: "/tmp/a").record
        reg.update(id: a.id) { $0.claudeSessionID = "s1"; $0.claudeWasRunning = true }
        #expect(reg.records[0].claudeSessionID == "s1")
        #expect(reg.records[0].claudeWasRunning)
        reg.update(id: UUID()) { $0.claudeSessionID = "zzz" }
        #expect(reg.records[0].claudeSessionID == "s1")
    }

    @Test func guardarYCargarDevuelveLoMismo() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("sub/sessions.json")
        var reg = SessionRegistry()
        reg.add(path: "/tmp/a")
        let b = reg.add(path: "/tmp/b").record
        reg.update(id: b.id) { $0.claudeSessionID = "abc"; $0.claudeWasRunning = true }
        reg.isSplit = true
        try reg.save(to: url)
        let loaded = SessionRegistry.load(from: url)
        #expect(loaded.records == reg.records)
        #expect(loaded.isSplit)
    }

    @Test func guardarSinCambiosNoEscribeYElBakEsLoAnterior() throws {
        let dir = try makeDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("sessions.json")
        var reg = SessionRegistry()
        reg.add(path: "/tmp/a")
        let first = try reg.save(to: url, lastSaved: nil)
        let stamp = try FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate] as? Date
        Thread.sleep(forTimeInterval: 0.02)
        #expect(try reg.save(to: url, lastSaved: first) == first)
        #expect(try FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate] as? Date == stamp)
        reg.add(path: "/tmp/b")
        let second = try reg.save(to: url, lastSaved: first)
        #expect(try Data(contentsOf: url) == second)
        #expect(try Data(contentsOf: SessionRegistry.backupURL(for: url)) == first)
    }

    private func makeDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    @Test func cargarFicheroInexistenteDaRegistroVacioSinRenombrar() throws {
        let dir = try makeDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("sessions.json")
        #expect(SessionRegistry.load(from: url).records.isEmpty)
        #expect(try FileManager.default.contentsOfDirectory(atPath: dir.path).isEmpty)
    }

    @Test func cargarFicheroCorruptoLoApartaYDaRegistroVacio() throws {
        let dir = try makeDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("sessions.json")
        try Data("{no json".utf8).write(to: url)
        let loaded = SessionRegistry.load(from: url)
        #expect(loaded.records.isEmpty)
        #expect(!loaded.isSplit)
        let names = try FileManager.default.contentsOfDirectory(atPath: dir.path)
        #expect(!names.contains("sessions.json"))
        let corrupt = try #require(names.first { $0.hasPrefix("sessions.json.corrupt-") })
        #expect(try Data(contentsOf: dir.appendingPathComponent(corrupt)) == Data("{no json".utf8))
    }

    @Test func guardarDejaLaVersionAnteriorEnBak() throws {
        let dir = try makeDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("sessions.json")
        var reg = SessionRegistry()
        reg.add(path: "/tmp/a")
        try reg.save(to: url)
        #expect(!FileManager.default.fileExists(atPath: SessionRegistry.backupURL(for: url).path))

        let first = reg
        reg.add(path: "/tmp/b")
        try reg.save(to: url)
        #expect(SessionRegistry.load(from: SessionRegistry.backupURL(for: url)).records == first.records)

        // Guardar lo mismo no pisa la copia con una idéntica al fichero actual.
        try reg.save(to: url)
        #expect(SessionRegistry.load(from: SessionRegistry.backupURL(for: url)).records == first.records)
    }

    @Test func ficheroCorruptoSeRecuperaDesdeBak() throws {
        let dir = try makeDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("sessions.json")
        var reg = SessionRegistry()
        reg.add(path: "/tmp/a")
        try reg.save(to: url)
        reg.add(path: "/tmp/b")
        try reg.save(to: url)
        try Data("{roto".utf8).write(to: url)

        let loaded = SessionRegistry.load(from: url)
        #expect(loaded.records.map(\.path) == ["/tmp/a"])
        let names = try FileManager.default.contentsOfDirectory(atPath: dir.path)
        #expect(names.contains { $0.hasPrefix("sessions.json.corrupt-") })
    }

    @Test func unFicheroCorruptoNoSeCopiaABak() throws {
        let dir = try makeDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("sessions.json")
        try Data("{roto".utf8).write(to: url)
        var reg = SessionRegistry()
        reg.add(path: "/tmp/a")
        try reg.save(to: url)
        #expect(!FileManager.default.fileExists(atPath: SessionRegistry.backupURL(for: url).path))
    }

    @Test func cargarJSONAntiguoSinClavesOpcionales() throws {
        let dir = try makeDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("sessions.json")
        let id = UUID()
        try Data(#"{"records":[{"id":"\#(id.uuidString)","path":"/tmp/a"}]}"#.utf8).write(to: url)
        let loaded = SessionRegistry.load(from: url)
        #expect(loaded.records == [SessionRecord(id: id, path: "/tmp/a")])
        #expect(!loaded.isSplit)
        #expect(try FileManager.default.contentsOfDirectory(atPath: dir.path) == ["sessions.json"])
    }

    // MARK: - fijar, color y reordenar

    @Test func recordAntiguoCargaSinFijarNiColor() throws {
        let json = #"{"id":"\#(UUID().uuidString)","path":"/tmp/a"}"#
        let record = try JSONDecoder().decode(SessionRecord.self, from: Data(json.utf8))
        #expect(record.pinned == false)
        #expect(record.colorIndex == nil)
    }

    @Test func recordNuevoConservaFijarYColor() throws {
        let record = SessionRecord(path: "/tmp/a", pinned: true, colorIndex: 3)
        let data = try JSONEncoder().encode(record)
        let back = try JSONDecoder().decode(SessionRecord.self, from: data)
        #expect(back == record)
        #expect(back.pinned)
        #expect(back.colorIndex == 3)
    }

    @Test func colorFueraDeRangoEsAutomatico() {
        #expect(SessionRecord.cleanColor(6) == nil)
        #expect(SessionRecord.cleanColor(-1) == nil)
        #expect(SessionRecord.cleanColor(5) == 5)
        #expect(SessionRecord.cleanColor(nil) == nil)
    }

    @Test func reorderAplicaLaPermutacion() {
        var reg = SessionRegistry()
        let a = reg.addNew(path: "/tmp/a"), b = reg.addNew(path: "/tmp/b"), c = reg.addNew(path: "/tmp/c")
        reg.reorder(to: [c.id, a.id, b.id])
        #expect(reg.records.map(\.id) == [c.id, a.id, b.id])
    }

    @Test func reorderIgnoraListasQueNoCoinciden() {
        var reg = SessionRegistry()
        let a = reg.addNew(path: "/tmp/a"), b = reg.addNew(path: "/tmp/b")
        reg.reorder(to: [b.id])
        #expect(reg.records.map(\.id) == [a.id, b.id])
        reg.reorder(to: [b.id, a.id, UUID()])
        #expect(reg.records.map(\.id) == [a.id, b.id])
        reg.reorder(to: [b.id, b.id])
        #expect(reg.records.map(\.id) == [a.id, b.id])
    }

    @Test func addNewConTipo() {
        var reg = SessionRegistry()
        #expect(reg.addNew(path: "/tmp/x", kind: .terminal).kind == .terminal)
        #expect(reg.addNew(path: "/tmp/x").kind == .claude)
    }
}
