import Foundation
import Testing
@testable import DuplicadosCore

@Suite struct SimilarRemoverTests {
    struct Setup {
        let sb: Sandbox
        let group: SimilarGroup
        let keeper: SimilarPhoto
        let other: SimilarPhoto
        let remover: SimilarRemover
        let log: TrashLog
    }

    func setup() async throws -> Setup {
        let sb = try Sandbox()
        try sb.write("fotos/grande.jpg", FakeAnalyzer.data(w: 4000, h: 3000, v: [0]))
        try sb.write("whatsapp/pequena.jpg", FakeAnalyzer.data(w: 1600, h: 1200, v: [0.01]))
        let r = try await SimilarPhotoFinder(analyzer: FakeAnalyzer(), options: SimilarOptions(maximumDistance: 1))
            .find(in: [sb.root.appendingPathComponent("fotos"), sb.root.appendingPathComponent("whatsapp")])
        let g = try #require(r.groups(threshold: 0.1).first)
        let keeper = SimilarKeeperRule.highestResolution.keeper(in: g)
        let other = g.photos.first { $0 != keeper }!
        let log = TrashLog(fileURL: sb.root.appendingPathComponent("registro/registro.json"))
        let remover = SimilarRemover(trasher: FolderTrasher(folder: sb.root.appendingPathComponent("papelera")), log: log)
        return Setup(sb: sb, group: g, keeper: keeper, other: other, remover: remover, log: log)
    }
    func exists(_ p: SimilarPhoto) -> Bool { FileManager.default.fileExists(atPath: p.id) }

    @Test func mueveLaMarcadaYNuncaLaQueSeQueda() async throws {
        let s = try await setup()
        #expect(s.keeper.record.url.lastPathComponent == "grande.jpg")
        let outcome = await s.remover.moveToTrash([SimilarPlanItem(group: s.group, keeper: s.keeper, toTrash: [s.other])])
        #expect(outcome.failures.isEmpty)
        #expect(exists(s.keeper))
        #expect(!exists(s.other))
        #expect(outcome.batch?.entries.first?.kind == .similar)
    }

    @Test func rechazaUnPlanQueIncluyeLaQueSeQueda() async throws {
        let s = try await setup()
        let outcome = await s.remover.moveToTrash([SimilarPlanItem(group: s.group, keeper: s.keeper, toTrash: [s.keeper, s.other])])
        #expect(exists(s.keeper))
        #expect(!outcome.failures.isEmpty)
    }

    @Test func noMueveNadaSiLaQueSeQuedaHaCambiado() async throws {
        let s = try await setup()
        var data = try Data(contentsOf: s.keeper.record.url); data[data.count - 2] ^= 1   // mismo tamaño
        try data.write(to: s.keeper.record.url)
        try FileManager.default.setAttributes([.modificationDate: s.keeper.record.modificationDate!], ofItemAtPath: s.keeper.id)
        let outcome = await s.remover.moveToTrash([SimilarPlanItem(group: s.group, keeper: s.keeper, toTrash: [s.other])])
        #expect(exists(s.other))
        #expect(outcome.batch == nil)
        #expect(outcome.failures.count == 1)
    }

    @Test func noMueveUnaMarcadaQueHaCambiado() async throws {
        let s = try await setup()
        try Data("ya es otra foto".utf8).write(to: s.other.record.url)
        let outcome = await s.remover.moveToTrash([SimilarPlanItem(group: s.group, keeper: s.keeper, toTrash: [s.other])])
        #expect(exists(s.other))
        #expect(outcome.batch == nil)
        #expect(outcome.failures.count == 1)
    }

    @Test func deshacerDevuelveLaFotoConElMismoRegistro() async throws {
        let s = try await setup()
        let batch = try #require(await s.remover.moveToTrash([SimilarPlanItem(group: s.group, keeper: s.keeper, toTrash: [s.other])]).batch)
        let failures = await DuplicateRemover(trasher: FolderTrasher(folder: s.sb.root), log: s.log).restore(batch.id)
        #expect(failures.isEmpty)
        #expect(exists(s.other))
    }

    @Test func unRegistroAntiguoSinTipoSigueCargando() throws {
        let sb = try Sandbox()
        let antiguo = """
        [{"date":"2026-11-27T17:11:00Z","entries":[{"freed":10,"hash":"abc","keeperPath":"/a","originalPath":"/b",
          "restored":false,"size":10,"trashedPath":"/t"}],"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF"}]
        """
        try sb.write("registro.json", antiguo)
        let log = TrashLog(fileURL: sb.root.appendingPathComponent("registro.json"))
        #expect(log.load().first?.entries.first?.kind == nil)
    }
}
