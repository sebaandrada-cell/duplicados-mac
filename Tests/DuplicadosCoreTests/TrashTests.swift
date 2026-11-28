import Foundation
import Testing
@testable import DuplicadosCore

/// Papelera falsa: mueve a una carpeta temporal, para no tocar la Papelera real en las pruebas.
struct FolderTrasher: Trasher {
    let folder: URL
    func trash(_ url: URL) throws -> URL {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let dest = folder.appendingPathComponent(UUID().uuidString + "-" + url.lastPathComponent)
        try FileManager.default.moveItem(at: url, to: dest)
        return dest
    }
}

@Suite struct TrashTests {
    struct Setup {
        let sb: Sandbox
        let remover: DuplicateRemover
        let group: DuplicateGroup
        let keeper: FileRecord
        let other: FileRecord
    }

    func setup() async throws -> Setup {
        let sb = try Sandbox()
        try sb.write("fotos/original.jpg", "imagen repetida")
        try sb.write("copias/copia.jpg", "imagen repetida")
        let result = try await DuplicateFinder().find(in: [sb.root.appendingPathComponent("fotos"),
                                                           sb.root.appendingPathComponent("copias")])
        let group = try #require(result.groups.first)
        let keeper = group.files.first { $0.url.lastPathComponent == "original.jpg" }!
        let other = group.files.first { $0.url.lastPathComponent == "copia.jpg" }!
        let remover = DuplicateRemover(trasher: FolderTrasher(folder: sb.root.appendingPathComponent("papelera")),
                                       log: TrashLog(fileURL: sb.root.appendingPathComponent("registro.json")))
        return Setup(sb: sb, remover: remover, group: group, keeper: keeper, other: other)
    }

    @Test func mueveLasCopiasYDejaElQueSeQueda() async throws {
        let s = try await setup()
        let outcome = await s.remover.moveToTrash([(s.group, s.keeper)])
        #expect(outcome.failures.isEmpty)
        #expect(FileManager.default.fileExists(atPath: s.keeper.path))
        #expect(!FileManager.default.fileExists(atPath: s.other.path))
        let batch = try #require(outcome.batch)
        #expect(batch.entries.map(\.originalPath) == [s.other.path])
        #expect(batch.freedBytes == s.other.size)
        #expect(FileManager.default.fileExists(atPath: batch.entries[0].trashedPath))
    }

    @Test func guardaElRegistroEnDisco() async throws {
        let s = try await setup()
        let outcome = await s.remover.moveToTrash([(s.group, s.keeper)])
        let saved = s.remover.log.load()
        #expect(saved.count == 1)
        #expect(saved.first?.id == outcome.batch?.id)
        #expect(saved.first?.entries.first?.keeperPath == s.keeper.path)
    }

    @Test func noMueveUnArchivoQueHaCambiadoDesdeElEscaneo() async throws {
        let s = try await setup()
        try Data("ahora es distinto!".utf8).write(to: s.other.url)
        let outcome = await s.remover.moveToTrash([(s.group, s.keeper)])
        #expect(FileManager.default.fileExists(atPath: s.other.path))
        #expect(outcome.batch == nil)
        #expect(outcome.failures.count == 1)
    }

    @Test func noMueveNadaSiElQueSeQuedaYaNoExiste() async throws {
        let s = try await setup()
        try FileManager.default.removeItem(at: s.keeper.url)
        let outcome = await s.remover.moveToTrash([(s.group, s.keeper)])
        #expect(FileManager.default.fileExists(atPath: s.other.path))
        #expect(outcome.batch == nil)
        #expect(outcome.failures.count == 1)
    }

    @Test func noMueveEnlacesDurosDelQueSeQueda() async throws {
        let sb = try Sandbox()
        let orig = try sb.write("a/orig.dat", "datos datos datos")
        try FileManager.default.linkItem(at: orig, to: sb.root.appendingPathComponent("a/enlace.dat"))
        try sb.write("b/copia.dat", "datos datos datos")
        let group = try #require(try await DuplicateFinder().find(in: [sb.root]).groups.first)
        let keeper = group.files.first { $0.url.lastPathComponent == "orig.dat" }!
        let remover = DuplicateRemover(trasher: FolderTrasher(folder: sb.root.appendingPathComponent("papelera")),
                                       log: TrashLog(fileURL: sb.root.appendingPathComponent("registro.json")))
        let outcome = await remover.moveToTrash([(group, keeper)])
        #expect(FileManager.default.fileExists(atPath: sb.root.appendingPathComponent("a/enlace.dat").path))
        #expect(outcome.batch?.entries.map { URL(fileURLWithPath: $0.originalPath).lastPathComponent } == ["copia.dat"])
    }

    @Test func deshacerDevuelveLosArchivosASuSitio() async throws {
        let s = try await setup()
        let outcome = await s.remover.moveToTrash([(s.group, s.keeper)])
        let batch = try #require(outcome.batch)
        let failures = await s.remover.restore(batch.id)
        #expect(failures.isEmpty)
        #expect(FileManager.default.fileExists(atPath: s.other.path))
        #expect(try String(contentsOf: s.other.url, encoding: .utf8) == "imagen repetida")
        #expect(s.remover.log.load().first?.isFullyRestored == true)
    }

    @Test func deshacerNoPisaUnArchivoNuevoEnLaRutaOriginal() async throws {
        let s = try await setup()
        let outcome = await s.remover.moveToTrash([(s.group, s.keeper)])
        try Data("archivo nuevo".utf8).write(to: s.other.url)
        let failures = await s.remover.restore(try #require(outcome.batch).id)
        #expect(failures.count == 1)
        #expect(try String(contentsOf: s.other.url, encoding: .utf8) == "archivo nuevo")
        #expect(s.remover.log.load().first?.isFullyRestored == false)
    }
}
