import DuplicadosCore
import Foundation
import Testing
@testable import DuplicadosUI

/// Papelera falsa lenta, para poder actuar mientras mueve.
struct SlowTrasher: Trasher {
    let inner: FolderTrasher
    let delay: TimeInterval
    /// Mueve y después espera: así el test puede cancelar entre un archivo y el siguiente.
    func trash(_ url: URL) throws -> URL {
        let moved = try inner.trash(url)
        Thread.sleep(forTimeInterval: delay)
        return moved
    }
}

/// Papelera falsa con «compuerta»: tras mover el primer archivo avisa y se queda parada hasta que la
/// prueba la suelta. Así se puede cancelar exactamente entre el primer archivo y el segundo, sin tiempos.
final class GateTrasher: Trasher, @unchecked Sendable {
    let inner: FolderTrasher
    let firstMoved = DispatchSemaphore(value: 0)
    let release = DispatchSemaphore(value: 0)
    private let lock = NSLock()
    private var calls = 0
    init(folder: URL) { inner = FolderTrasher(folder: folder) }
    func trash(_ url: URL) throws -> URL {
        let moved = try inner.trash(url)
        let isFirst = lock.withLock { calls += 1; return calls == 1 }
        if isFirst {
            firstMoved.signal()
            release.wait()
        }
        return moved
    }
}

@MainActor @Suite struct RevisionModelTests {
    final class Env {
        let root: URL
        init() throws {
            root = FileManager.default.temporaryDirectory.appendingPathComponent("dup-rev-\(UUID().uuidString)")
            for (path, text) in [("a/uno.txt", "contenido A"), ("b/uno.txt", "contenido A"),
                                 ("a/dos.txt", "contenido B!"), ("b/dos.txt", "contenido B!")] {
                let url = root.appendingPathComponent(path)
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try Data(text.utf8).write(to: url)
            }
        }
        deinit { try? FileManager.default.removeItem(at: root) }
        func exists(_ p: String) -> Bool { FileManager.default.fileExists(atPath: root.appendingPathComponent(p).path) }
    }

    func model(_ env: Env, delay: TimeInterval) async -> ScanModel {
        await model(env, trasher: SlowTrasher(inner: FolderTrasher(folder: env.root.appendingPathComponent("papelera")), delay: delay))
    }

    func model(_ env: Env, trasher: any Trasher) async -> ScanModel {
        let remover = DuplicateRemover(trasher: trasher,
                                       log: TrashLog(fileURL: env.root.appendingPathComponent("registro.json")))
        let m = ScanModel(remover: remover)
        m.add([env.root.appendingPathComponent("a"), env.root.appendingPathComponent("b")])
        m.rule = .shortestPath
        m.start()
        await m.waitForScan()
        return m
    }

    func until(_ cond: () -> Bool) async {
        for _ in 0..<250 where !cond() { try? await Task.sleep(for: .milliseconds(20)) }
    }

    @Test func mientrasMueveNoSePuedeBuscarNiCambiarCarpetas() async throws {
        let env = try Env()
        let m = await model(env, delay: 0.3)
        let folders = m.folders
        m.startTrash()
        await until { m.isTrashing }
        #expect(m.isTrashing)
        m.start()
        m.add([env.root])
        m.remove(folders[0])
        m.cancel()
        #expect(m.folders == folders)
        #expect(m.state == .finished)
        await m.waitForTrash()
        #expect(m.lastBatch?.entries.count == 2)
    }

    @Test func cancelarElMovimientoParaEntreArchivos() async throws {
        let env = try Env()
        let gate = GateTrasher(folder: env.root.appendingPathComponent("papelera"))
        let m = await model(env, trasher: gate)
        m.startTrash()
        // Espera fuera del hilo principal a que se mueva el primer archivo; la Papelera queda parada.
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            DispatchQueue.global().async { gate.firstMoved.wait(); c.resume() }
        }
        m.cancelTrash()
        gate.release.signal()
        await m.waitForTrash()
        let moved = [env.exists("b/dos.txt"), env.exists("b/uno.txt")].filter { !$0 }.count
        #expect(moved == 1)
        #expect(m.lastBatch?.entries.count == 1)
        #expect(!m.isTrashing)
    }

    @Test func detectaRutasSincronizadasEnLaNube() {
        #expect(ScanModel.isCloudSynced("/Users/x/Library/Mobile Documents/com~apple~CloudDocs/a.jpg"))
        #expect(ScanModel.isCloudSynced("/Users/x/Library/CloudStorage/Dropbox/a.jpg"))
        #expect(!ScanModel.isCloudSynced("/Users/x/Pictures/a.jpg"))
    }
}
