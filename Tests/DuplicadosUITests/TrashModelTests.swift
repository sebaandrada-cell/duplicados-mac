import DuplicadosCore
import Foundation
import Testing
@testable import DuplicadosUI

struct FolderTrasher: Trasher {
    let folder: URL
    func trash(_ url: URL) throws -> URL {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let dest = folder.appendingPathComponent(UUID().uuidString + "-" + url.lastPathComponent)
        try FileManager.default.moveItem(at: url, to: dest)
        return dest
    }
}

@MainActor @Suite struct TrashModelTests {
    final class Env {
        let root: URL
        init() throws {
            root = FileManager.default.temporaryDirectory.appendingPathComponent("dup-trash-\(UUID().uuidString)")
            for (path, text) in [("a/uno.txt", "contenido A"), ("b/uno.txt", "contenido A"),
                                 ("a/dos.txt", "contenido B!"), ("c/dos.txt", "contenido B!")] {
                let url = root.appendingPathComponent(path)
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try Data(text.utf8).write(to: url)
            }
        }
        deinit { try? FileManager.default.removeItem(at: root) }
        var remover: DuplicateRemover {
            DuplicateRemover(trasher: FolderTrasher(folder: root.appendingPathComponent("papelera")),
                             log: TrashLog(fileURL: root.appendingPathComponent("registro.json")))
        }
        func exists(_ p: String) -> Bool { FileManager.default.fileExists(atPath: root.appendingPathComponent(p).path) }
    }

    func scanned(_ env: Env) async -> ScanModel {
        let model = ScanModel(remover: env.remover)
        model.add([env.root.appendingPathComponent("a"), env.root.appendingPathComponent("b"),
                   env.root.appendingPathComponent("c")])
        model.rule = .shortestPath
        model.start()
        await model.waitForScan()
        return model
    }

    @Test func elPlanCuentaArchivosYBytes() async throws {
        let env = try Env()
        let model = await scanned(env)
        #expect(model.trashCount == 2)
        #expect(model.trashBytes == model.totalReclaimable)
    }

    @Test func moverQuitaLosGruposYDeshacerLosDevuelve() async throws {
        let env = try Env()
        let model = await scanned(env)
        await model.moveToTrash()
        #expect(env.exists("a/uno.txt") && env.exists("a/dos.txt"))
        #expect(!env.exists("b/uno.txt") && !env.exists("c/dos.txt"))
        #expect(model.result?.groups.isEmpty == true)
        #expect(model.lastBatch?.entries.count == 2)
        #expect(model.history.count == 1)

        #expect(model.restoredCount == nil)
        await model.undoLast()
        #expect(env.exists("b/uno.txt") && env.exists("c/dos.txt"))
        #expect(model.lastBatch == nil)
        #expect(model.restoredCount == 2)   // para el aviso «devueltos a su sitio»
        #expect(model.history.first?.isFullyRestored == true)
    }

    @Test func unGrupoExcluidoNoSeToca() async throws {
        let env = try Env()
        let model = await scanned(env)
        let group = try #require(model.result?.groups.first { $0.files.contains { $0.path.hasSuffix("uno.txt") } })
        model.setExcluded(true, group)
        #expect(model.trashCount == 1)
        await model.moveToTrash()
        #expect(env.exists("b/uno.txt"))
        #expect(!env.exists("c/dos.txt"))
        #expect(model.result?.groups.count == 1)
    }
}
