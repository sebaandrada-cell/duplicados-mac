import Foundation
import Testing
@testable import DuplicadosCore

/// Carpeta temporal que se borra al terminar cada prueba.
final class Sandbox {
    let root: URL
    init() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("duplicados-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }
    deinit { try? FileManager.default.removeItem(at: root) }

    @discardableResult
    func write(_ relative: String, _ data: Data) throws -> URL {
        let url = root.appendingPathComponent(relative)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url)
        return url
    }

    @discardableResult
    func write(_ relative: String, _ text: String) throws -> URL {
        try write(relative, Data(text.utf8))
    }
}

func randomData(_ count: Int, seed: UInt8 = 0) -> Data {
    var g = SystemRandomNumberGenerator()
    var d = Data((0..<count).map { _ in UInt8.random(in: 0...255, using: &g) })
    if count > 0 { d[0] = seed }
    return d
}

@Suite struct DuplicateFinderTests {
    @Test func encuentraCopiasExactasYDescartaDistintos() async throws {
        let sb = try Sandbox()
        try sb.write("a/foto.jpg", "contenido igual")
        try sb.write("b/copia.jpg", "contenido igual")
        try sb.write("c/otra.jpg", "contenido distint")   // mismo tamaño, distinto contenido
        try sb.write("d/unico.txt", "solo uno")

        let result = try await DuplicateFinder().find(in: [sb.root])
        #expect(result.groups.count == 1)
        let names = result.groups[0].files.map(\.url.lastPathComponent).sorted()
        #expect(names == ["copia.jpg", "foto.jpg"])
    }

    @Test func archivosGrandesConMismoInicioPeroFinalDistinto() async throws {
        let sb = try Sandbox()
        let base = randomData(200 * 1024)
        var changed = base
        changed[changed.count - 1] &+= 1
        try sb.write("x/grande1.bin", base)
        try sb.write("y/grande2.bin", base)
        try sb.write("z/casi.bin", changed)

        let result = try await DuplicateFinder().find(in: [sb.root])
        #expect(result.groups.count == 1)
        #expect(result.groups[0].files.count == 2)
        #expect(!result.groups[0].files.contains { $0.url.lastPathComponent == "casi.bin" })
    }

    @Test func ignoraVaciosYTamanoMinimo() async throws {
        let sb = try Sandbox()
        try sb.write("vacio1", Data())
        try sb.write("vacio2", Data())
        try sb.write("p1", "abc")
        try sb.write("p2", "abc")

        let all = try await DuplicateFinder().find(in: [sb.root])
        #expect(all.groups.count == 1)   // los vacíos nunca cuentan

        let big = try await DuplicateFinder(options: ScanOptions(minimumSize: 10)).find(in: [sb.root])
        #expect(big.groups.isEmpty)
    }

    @Test func enlacesDurosNoPrometenAhorro() async throws {
        let sb = try Sandbox()
        let datos = randomData(10_000)
        let original = try sb.write("orig.dat", datos)
        let link = sb.root.appendingPathComponent("enlace.dat")
        try FileManager.default.linkItem(at: original, to: link)

        // Solo enlaces duros del mismo archivo: no es un duplicado real.
        let soloEnlaces = try await DuplicateFinder().find(in: [sb.root])
        #expect(soloEnlaces.groups.isEmpty)

        // Con una copia real: grupo de 3 rutas, 2 archivos físicos, ahorro = 1 archivo.
        // Copia real escribiendo los bytes (copyItem haría un clon APFS).
        try sb.write("copia.dat", datos)
        let conCopia = try await DuplicateFinder().find(in: [sb.root])
        #expect(conCopia.groups.count == 1)
        let g = conCopia.groups[0]
        #expect(g.files.count == 3)
        #expect(g.physicalCount == 2)
        let keeper = g.files.first { $0.url.lastPathComponent == "orig.dat" }!
        #expect(g.reclaimableBytes(keeping: keeper) == 10_000)
        // Si me quedo con la copia, borrar orig + enlace sí libera 10 000 bytes.
        let copia = g.files.first { $0.url.lastPathComponent == "copia.dat" }!
        #expect(g.reclaimableBytes(keeping: copia) == 10_000)
    }

    @Test func clonApfsNoPrometeAhorro() async throws {
        let sb = try Sandbox()
        let original = try sb.write("orig.mov", randomData(256 * 1024))
        let clone = sb.root.appendingPathComponent("clon.mov")
        // En APFS, copyItem hace un clon (comparte bloques).
        try FileManager.default.copyItem(at: original, to: clone)
        guard FileScanner.privateSize(path: clone.path) != nil else {
            // El volumen temporal no es APFS: no se puede comprobar aquí.
            return
        }
        let result = try await DuplicateFinder().find(in: [sb.root])
        #expect(result.groups.count == 1)
        let g = result.groups[0]
        let keeper = g.files.first { $0.url.lastPathComponent == "orig.mov" }!
        #expect(g.reclaimableBytes(keeping: keeper) < 256 * 1024 / 10)
    }

    @Test func excluyeFototecaDeFotosYPaquetes() async throws {
        let sb = try Sandbox()
        try sb.write("Fotos.photoslibrary/originals/a.heic", "foto")
        try sb.write("Fotos.photoslibrary/originals/b.heic", "foto")
        try sb.write("Mi.app/Contents/x", "foto")
        try sb.write("sueltas/a.heic", "foto")

        let result = try await DuplicateFinder().find(in: [sb.root])
        #expect(result.groups.isEmpty)   // solo queda una copia fuera de fototeca y paquete
        #expect(result.skipped.contains { $0.reason == .photosLibrary })
    }

    @Test func noEntraEnLaFototecaAunqueSeElijaUnaCarpetaDeDentro() async throws {
        let sb = try Sandbox()
        try sb.write("Fotos.photoslibrary/originals/a.heic", "foto")
        try sb.write("Fotos.photoslibrary/originals/b.heic", "foto")

        let dentro = sb.root.appendingPathComponent("Fotos.photoslibrary/originals")
        let result = try await DuplicateFinder().find(in: [dentro])
        #expect(result.groups.isEmpty)
        #expect(result.filesScanned == 0)
        #expect(result.skipped.contains { $0.reason == .photosLibrary })
    }

    @Test func ignoraEnlacesSimbolicosYRaicesRepetidas() async throws {
        let sb = try Sandbox()
        let a = try sb.write("dir/a.txt", "hola mundo")
        try FileManager.default.createSymbolicLink(at: sb.root.appendingPathComponent("dir/link.txt"),
                                                   withDestinationURL: a)
        let result = try await DuplicateFinder().find(in: [sb.root, sb.root.appendingPathComponent("dir")])
        #expect(result.groups.isEmpty)
        #expect(result.filesScanned == 1)
    }
}

@Suite struct KeeperPolicyTests {
    func record(_ path: String, created: TimeInterval) -> FileRecord {
        FileRecord(url: URL(fileURLWithPath: path), size: 10, device: 1, inode: UInt64(path.hashValue.magnitude),
                   creationDate: Date(timeIntervalSince1970: created), modificationDate: nil, privateSize: nil)
    }

    @Test func eligeSegunRegla() {
        let g = DuplicateGroup(hash: "h", size: 10, files: [
            record("/Users/x/Descargas/copia/foto.jpg", created: 300),
            record("/Users/x/Fotos/foto.jpg", created: 100),
            record("/Volumes/Disco/f.jpg", created: 200),
        ])
        #expect(KeeperPolicy.oldest.keeper(in: g).path == "/Users/x/Fotos/foto.jpg")
        #expect(KeeperPolicy.shortestPath.keeper(in: g).path == "/Volumes/Disco/f.jpg")
        #expect(KeeperPolicy.preferFolders([URL(fileURLWithPath: "/Users/x/Descargas")]).keeper(in: g).path
                == "/Users/x/Descargas/copia/foto.jpg")
        #expect(KeeperPolicy.preferFolders([URL(fileURLWithPath: "/nada")]).keeper(in: g).path
                == "/Users/x/Fotos/foto.jpg")
    }

    @Test func carpetaPreferidaBajoPrivate() throws {
        // macOS quita «/private» al normalizar rutas que existen; ambas formas deben coincidir.
        let sb = try Sandbox()
        let base = "/private" + sb.root.path   // /private/var/folders/...
        try sb.write("sub/copia.txt", "x")
        let g = DuplicateGroup(hash: "h", size: 10, files: [
            record(base + "/a.txt", created: 100),
            record(base + "/sub/copia.txt", created: 200),
        ])
        let pref = URL(fileURLWithPath: base + "/sub")
        #expect(KeeperPolicy.preferFolders([pref]).keeper(in: g).path == base + "/sub/copia.txt")
    }
}
