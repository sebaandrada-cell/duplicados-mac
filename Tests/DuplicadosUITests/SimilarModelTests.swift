import DuplicadosCore
import Foundation
import Testing
@testable import DuplicadosUI

/// Analizador falso para el modelo: cada «foto» es un JSON con medidas y un vector.
struct JSONAnalyzer: PhotoAnalyzing {
    struct Spec: Codable { var w: Int; var h: Int; var v: [Double] }
    func spec(_ url: URL) throws -> Spec { try JSONDecoder().decode(Spec.self, from: Data(contentsOf: url)) }
    func info(for url: URL) throws -> ImageInfo { let s = try spec(url); return ImageInfo(pixelWidth: s.w, pixelHeight: s.h, captureDate: nil) }
    func featurePrint(for url: URL, maxPixelSize: Int) async throws -> [Double] { try spec(url).v }
    func distance(_ a: [Double], _ b: [Double]) throws -> Double { sqrt(zip(a, b).map { ($0 - $1) * ($0 - $1) }.reduce(0, +)) }
}

@MainActor @Suite struct SimilarModelTests {
    final class Env {
        let root: URL
        init() throws {
            root = FileManager.default.temporaryDirectory.appendingPathComponent("dup-sim-\(UUID().uuidString)")
            try put("fotos/grande.jpg", w: 4000, h: 3000, v: [0])
            try put("whatsapp/pequena.jpg", w: 1600, h: 1200, v: [0.05])
            try put("otras/parecida.jpg", w: 2000, h: 1500, v: [0.3])
        }
        func put(_ p: String, w: Int, h: Int, v: [Double]) throws {
            let url = root.appendingPathComponent(p)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(JSONAnalyzer.Spec(w: w, h: h, v: v)).write(to: url)
        }
        deinit { try? FileManager.default.removeItem(at: root) }
        func exists(_ p: String) -> Bool { FileManager.default.fileExists(atPath: root.appendingPathComponent(p).path) }
        var log: TrashLog { TrashLog(fileURL: root.appendingPathComponent("registro.json")) }
    }

    func scanned(_ env: Env) async -> SimilarModel {
        let m = SimilarModel(analyzer: JSONAnalyzer(),
                             remover: SimilarRemover(trasher: FolderTrasher(folder: env.root.appendingPathComponent("papelera")), log: env.log))
        m.threshold = 0.1
        m.start(folders: [env.root])
        await m.waitForScan()
        return m
    }

    @Test func ningunaFotoVieneMarcada() async throws {
        let env = try Env()
        let m = await scanned(env)
        #expect(m.state == .finished)
        #expect(m.groups.count == 1)
        #expect(m.trashCount == 0)
    }

    @Test func seQuedaLaGrandeYNoSePuedeMarcar() async throws {
        let env = try Env()
        let m = await scanned(env)
        let g = try #require(m.groups.first)
        let keeper = m.keeper(in: g)
        #expect(keeper.record.url.lastPathComponent == "grande.jpg")
        m.setMarked(true, keeper, in: g)
        #expect(m.trashCount == 0)
    }

    @Test func marcarMoverYDeshacer() async throws {
        let env = try Env()
        let m = await scanned(env)
        let g = try #require(m.groups.first)
        let small = g.photos.first { $0.record.url.lastPathComponent == "pequena.jpg" }!
        m.setMarked(true, small, in: g)
        #expect(m.trashCount == 1)
        await m.moveToTrash()
        #expect(!env.exists("whatsapp/pequena.jpg") && env.exists("fotos/grande.jpg"))
        #expect(m.groups.isEmpty)
        #expect(m.lastBatch?.entries.first?.kind == .similar)
        await m.undoLast()
        #expect(env.exists("whatsapp/pequena.jpg"))
        #expect(m.restoredCount == 1)
    }

    @Test func elegirComoQueSeQuedaUnaMarcadaLaDesmarca() async throws {
        let env = try Env()
        let m = await scanned(env)
        let g = try #require(m.groups.first)
        let small = g.photos.first { $0.record.url.lastPathComponent == "pequena.jpg" }!
        m.setMarked(true, small, in: g)
        m.setKeeper(small, in: g)
        #expect(m.keeper(in: g) == small)
        #expect(m.trashCount == 0)
    }

    @Test func siElGrupoCambiaAlMoverElUmbralSePierdenLasMarcas() async throws {
        let env = try Env()
        let m = await scanned(env)
        let g = try #require(m.groups.first)
        m.setMarked(true, g.photos.first { $0.record.url.lastPathComponent == "pequena.jpg" }!, in: g)
        m.threshold = 0.5          // entra la tercera foto: el grupo es otro
        #expect(m.groups.first?.photos.count == 3)
        #expect(m.trashCount == 0)
        m.threshold = 0.1          // vuelve el grupo original: sus marcas siguen
        #expect(m.trashCount == 1)
    }

    @Test func cambiarLasCarpetasDescartaElResultado() async throws {
        let env = try Env()
        let m = await scanned(env)
        m.reset()
        #expect(m.state == .idle)
        #expect(m.groups.isEmpty)
    }
}
