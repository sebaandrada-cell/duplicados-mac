import DuplicadosCore
import Foundation
import Testing
@testable import DuplicadosUI

private final class Folder {
    let root: URL
    init() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("dup-ui-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }
    deinit { try? FileManager.default.removeItem(at: root) }
    func write(_ relative: String, _ text: String) throws {
        let url = root.appendingPathComponent(relative)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }
}

@MainActor @Suite struct ScanModelTests {
    private func scanned(_ f: Folder) async throws -> ScanModel {
        try f.write("a.txt", "mismo contenido")
        try f.write("sub/carpeta/copia.txt", "mismo contenido")
        let model = ScanModel()
        model.add([f.root])
        model.start()
        await model.waitForScan()
        return model
    }

    @Test func anadeCarpetasSinRepetirYPermiteQuitarlas() {
        let model = ScanModel()
        let a = URL(fileURLWithPath: "/tmp/a", isDirectory: true)
        model.add([a, a])
        model.add([URL(fileURLWithPath: "/tmp/a/")])
        #expect(model.folders.count == 1)
        model.remove(model.folders[0])
        #expect(model.folders.isEmpty)
    }

    @Test func sinCarpetasNoEscanea() {
        let model = ScanModel()
        model.start()
        #expect(model.state == .idle)
    }

    @Test func escaneaYDaLosGrupos() async throws {
        let f = try Folder()
        let model = try await scanned(f)
        #expect(model.state == .finished)
        #expect(model.result?.groups.count == 1)
        #expect(model.totalReclaimable > 0 || model.result?.groups.first?.files.first?.privateSize == 0)
    }

    @Test func laReglaYLaEleccionManualDecidenQueSeQueda() async throws {
        let f = try Folder()
        let model = try await scanned(f)
        let group = try #require(model.result?.groups.first)

        model.rule = .shortestPath
        #expect(model.keeper(in: group).url.lastPathComponent == "a.txt")

        model.rule = .preferredFolder
        model.preferredFolder = group.files.first { $0.url.lastPathComponent == "copia.txt" }!.url.deletingLastPathComponent()
        #expect(model.keeper(in: group).url.lastPathComponent == "copia.txt")

        let a = group.files.first { $0.url.lastPathComponent == "a.txt" }!
        model.setKeeper(a, in: group)
        #expect(model.keeper(in: group) == a)   // lo manual manda sobre la regla

        model.resetKeepers()
        #expect(model.keeper(in: group).url.lastPathComponent == "copia.txt")
    }

    @Test func cancelarVuelveAlInicioSinResultados() async throws {
        let f = try Folder()
        try f.write("a.txt", "x")
        let model = ScanModel()
        model.add([f.root])
        model.start()
        model.cancel()
        await model.waitForScan()
        #expect(model.state == .idle)
        #expect(model.result == nil)
    }

    @Test func cambiarLasCarpetasDescartaElResultadoAnterior() async throws {
        let f = try Folder()
        let model = try await scanned(f)
        model.remove(model.folders[0])
        #expect(model.result == nil)
        #expect(model.state == .idle)
    }
}
