import Foundation
import Testing
import UniformTypeIdentifiers
@testable import DuplicadosCore

/// Pruebas con Vision de verdad sobre imágenes generadas. Las distancias se imprimen para calibrar el umbral.
@Suite(.serialized) struct VisionAnalyzerTests {
    let analyzer = VisionAnalyzer()

    func d(_ a: URL, _ b: URL) async throws -> Double {
        let pa = try await analyzer.featurePrint(for: a, maxPixelSize: 512)
        let pb = try await analyzer.featurePrint(for: b, maxPixelSize: 512)
        return try analyzer.distance(pa, pb)
    }

    @Test func leeMedidasYFechaDeCaptura() throws {
        let sb = try Sandbox()
        let url = try TestImages.write(TestImages.scene(seed: 1, width: 640, height: 480),
                                       to: sb.root.appendingPathComponent("a.jpg"), exifDate: "2026:11:28 17:05:33")
        let info = try analyzer.info(for: url)
        #expect(info.pixelWidth == 640 && info.pixelHeight == 480)
        let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: try #require(info.captureDate))
        #expect(parts.year == 2026 && parts.month == 11 && parts.day == 28 && parts.hour == 17 && parts.minute == 5)
    }

    @Test func unArchivoQueNoEsImagenFalla() throws {
        let sb = try Sandbox()
        let url = try sb.write("rota.jpg", "no soy una imagen")
        #expect(throws: (any Error).self) { try analyzer.info(for: url) }
    }

    @Test func distanciasOrdenadasYCalibracion() async throws {
        let sb = try Sandbox()
        let base = TestImages.scene(seed: 42)
        let original = try TestImages.write(base, to: sb.root.appendingPathComponent("original.jpg"), quality: 0.95)
        let copia = sb.root.appendingPathComponent("copia.jpg")
        try FileManager.default.copyItem(at: original, to: copia)
        let recomprimida = try TestImages.write(base, to: sb.root.appendingPathComponent("q30.jpg"), quality: 0.3)
        let reducida = try TestImages.write(TestImages.resized(base, scale: 0.5), to: sb.root.appendingPathComponent("mitad.jpg"))
        let png = try TestImages.write(base, to: sb.root.appendingPathComponent("original.png"), type: .png)
        let heic = try TestImages.write(base, to: sb.root.appendingPathComponent("original.heic"), type: .heic, quality: 0.6)
        let rafaga = try TestImages.write(TestImages.scene(seed: 42, shift: 25), to: sb.root.appendingPathComponent("rafaga.jpg"))
        let distinta = try TestImages.write(TestImages.scene(seed: 7), to: sb.root.appendingPathComponent("otra.jpg"))
        let distinta2 = try TestImages.write(TestImages.scene(seed: 99), to: sb.root.appendingPathComponent("otra2.jpg"))

        let dCopia = try await d(original, copia)
        let dRecomp = try await d(original, recomprimida)
        let dReducida = try await d(original, reducida)
        let dPng = try await d(original, png)
        let dHeic = try await d(original, heic)
        let dRafaga = try await d(original, rafaga)
        let dDistinta = try await d(original, distinta)
        let dDistinta2 = try await d(original, distinta2)
        print("CALIBRACIÓN copia=\(dCopia) q30=\(dRecomp) mitad=\(dReducida) png=\(dPng) heic=\(dHeic) rafaga=\(dRafaga) distinta=\(dDistinta) distinta2=\(dDistinta2)")

        let lejos = min(dDistinta, dDistinta2)
        #expect(dCopia < 0.001)
        for (nombre, valor) in [("q30", dRecomp), ("mitad", dReducida), ("png", dPng), ("heic", dHeic)] {
            #expect(valor < lejos / 2, "\(nombre)=\(valor) frente a distinta=\(lejos)")
        }
        #expect(dRafaga < lejos, "rafaga=\(dRafaga) frente a distinta=\(lejos)")
    }

    @Test func buscadorRealAgrupaVariantesYNoLaDistinta() async throws {
        let sb = try Sandbox()
        let base = TestImages.scene(seed: 5)
        try TestImages.write(base, to: sb.root.appendingPathComponent("fotos/IMG_1.jpg"), quality: 0.95)
        try TestImages.write(TestImages.resized(base, scale: 0.5), to: sb.root.appendingPathComponent("whatsapp/IMG-1.jpg"), quality: 0.9)
        try TestImages.write(TestImages.scene(seed: 6), to: sb.root.appendingPathComponent("fotos/IMG_2.jpg"))
        let result = try await SimilarPhotoFinder(analyzer: analyzer, options: SimilarOptions(maximumDistance: 100))
            .find(in: [sb.root])
        // Imágenes sintéticas: su escala no es la de fotos reales, así que el umbral es propio de esta prueba.
        let threshold = 0.1
        let groups = result.groups(threshold: threshold)
        #expect(groups.count == 1)
        #expect(groups.first?.photos.map { $0.record.url.lastPathComponent }.sorted() == ["IMG-1.jpg", "IMG_1.jpg"])
        let keeper = try #require(groups.first.map(SimilarKeeperRule.highestResolution.keeper))
        #expect(keeper.record.url.lastPathComponent == "IMG_1.jpg")
    }
}
