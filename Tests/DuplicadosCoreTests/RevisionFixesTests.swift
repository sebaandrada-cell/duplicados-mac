import Foundation
import Testing
@testable import DuplicadosCore

/// Papelera falsa que ejecuta algo justo antes de mover (para simular cambios a mitad).
final class HookTrasher: Trasher, @unchecked Sendable {
    let inner: FolderTrasher
    var calls = 0
    let hook: (Int, URL) -> Void
    init(folder: URL, hook: @escaping (Int, URL) -> Void) {
        inner = FolderTrasher(folder: folder)
        self.hook = hook
    }
    func trash(_ url: URL) throws -> URL {
        calls += 1
        hook(calls, url)
        return try inner.trash(url)
    }
}

/// Fallos encontrados en la revisión del 28/11/2026.
@Suite struct RevisionFixesTests {
    func scan(_ sb: Sandbox) async throws -> [DuplicateGroup] {
        try await DuplicateFinder().find(in: [sb.root.appendingPathComponent("datos")]).groups
    }
    func remover(_ sb: Sandbox, trasher: (any Trasher)? = nil) -> DuplicateRemover {
        DuplicateRemover(trasher: trasher ?? FolderTrasher(folder: sb.root.appendingPathComponent("papelera")),
                         log: TrashLog(fileURL: sb.root.appendingPathComponent("registro/registro.json")))
    }
    func exists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }

    // C1
    @Test func noMueveSiElQueSeQuedaTieneOtroContenidoConMismoTamanoYFecha() async throws {
        let sb = try Sandbox()
        try sb.write("datos/a/original.jpg", "imagen repetida")
        let copia = try sb.write("datos/b/copia.jpg", "imagen repetida")
        let group = try #require(try await scan(sb).first)
        let keeper = group.files.first { $0.url.lastPathComponent == "original.jpg" }!
        try Data("imagen DISTINTA".utf8).write(to: keeper.url)          // mismo tamaño
        try FileManager.default.setAttributes([.modificationDate: keeper.modificationDate!], ofItemAtPath: keeper.path)

        let outcome = await remover(sb).moveToTrash([(group, keeper)])
        #expect(exists(copia))
        #expect(outcome.batch == nil)
        #expect(outcome.failures.count == 1)
    }

    // C2
    @Test func siElQueSeQuedaDesapareceAMitadNoSeMuevenMasCopias() async throws {
        let sb = try Sandbox()
        let orig = try sb.write("datos/a/orig.dat", "mismo contenido largo")
        try sb.write("datos/b/c1.dat", "mismo contenido largo")
        let c2 = try sb.write("datos/c/c2.dat", "mismo contenido largo")
        let group = try #require(try await scan(sb).first)
        let keeper = group.files.first { $0.url.lastPathComponent == "orig.dat" }!
        let trasher = HookTrasher(folder: sb.root.appendingPathComponent("papelera")) { n, _ in
            if n == 1 { try? FileManager.default.removeItem(at: orig) }   // otro proceso lo borra
        }
        let outcome = await remover(sb, trasher: trasher).moveToTrash([(group, keeper)])
        #expect(exists(c2))
        #expect(outcome.batch?.entries.count ?? 0 <= 1)
        #expect(!outcome.failures.isEmpty)
    }

    // I1
    @Test func unRegistroDanadoNoSePierde() async throws {
        let sb = try Sandbox()
        try sb.write("datos/a/x.txt", "repetido!")
        try sb.write("datos/b/y.txt", "repetido!")
        let basura = "esto no es JSON {"
        try sb.write("registro/registro.json", basura)
        let group = try #require(try await scan(sb).first)
        let r = remover(sb)
        let outcome = await r.moveToTrash([(group, group.files[0])])

        let dir = sb.root.appendingPathComponent("registro")
        let backups = try FileManager.default.contentsOfDirectory(atPath: dir.path).filter { $0.contains("dañado") }
        try #require(backups.count == 1)
        #expect(try String(contentsOf: dir.appendingPathComponent(backups[0]), encoding: .utf8) == basura)
        #expect(r.log.load().count == 1)
        #expect(outcome.failures.contains { $0.message.contains("dañado") })
    }

    // I2
    @Test func elRegistroSeGuardaTrasCadaGrupo() async throws {
        let sb = try Sandbox()
        try sb.write("datos/a/uno.txt", "contenido A")
        try sb.write("datos/b/uno.txt", "contenido A")
        try sb.write("datos/a/dos.txt", "contenido BB")
        try sb.write("datos/b/dos.txt", "contenido BB")
        let groups = try await scan(sb)
        #expect(groups.count == 2)
        let log = TrashLog(fileURL: sb.root.appendingPathComponent("registro/registro.json"))
        var entriesSeenOnSecond = -1
        let trasher = HookTrasher(folder: sb.root.appendingPathComponent("papelera")) { n, _ in
            if n == 2 { entriesSeenOnSecond = log.load().first?.entries.count ?? 0 }
        }
        let r = DuplicateRemover(trasher: trasher, log: log)
        _ = await r.moveToTrash(groups.map { ($0, KeeperPolicy.shortestPath.keeper(in: $0)) })
        #expect(entriesSeenOnSecond == 1)
        #expect(log.load().first?.entries.count == 2)
        #expect(log.load().count == 1)
    }

    // I3
    @Test func restaurarUnLoteQueNoEstaEnElRegistroAvisa() async throws {
        let sb = try Sandbox()
        let failures = await remover(sb).restore(UUID())
        #expect(failures.count == 1)
    }

    // I4
    @Test func restaurarNoDevuelveUnArchivoAjeno() async throws {
        let sb = try Sandbox()
        try sb.write("datos/a/orig.txt", "contenido original")
        let copia = try sb.write("datos/b/copia.txt", "contenido original")
        let group = try #require(try await scan(sb).first)
        let keeper = group.files.first { $0.url.lastPathComponent == "orig.txt" }!
        let r = remover(sb)
        let batch = try #require(await r.moveToTrash([(group, keeper)]).batch)
        let trashed = URL(fileURLWithPath: batch.entries[0].trashedPath)
        try Data("otro archivo, mismo nombre".utf8).write(to: trashed)

        let failures = await r.restore(batch.id)
        #expect(failures.count == 1)
        #expect(!exists(copia))
        #expect(exists(trashed))
    }

    // I7
    @Test func noEntraEnUnPaqueteAunqueSeElijaComoCarpeta() async throws {
        let sb = try Sandbox()
        try sb.write("Mi.app/Contents/Resources/a.dat", "dentro del paquete")
        try sb.write("Mi.app/Contents/Resources/b.dat", "dentro del paquete")
        for root in ["Mi.app", "Mi.app/Contents"] {
            let result = try await DuplicateFinder().find(in: [sb.root.appendingPathComponent(root)])
            #expect(result.groups.isEmpty, "raíz \(root)")
            #expect(result.filesScanned == 0, "raíz \(root)")
            #expect(result.skipped.contains { $0.reason == .package }, "raíz \(root)")
        }
    }
}
