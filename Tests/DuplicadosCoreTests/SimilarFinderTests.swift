import Foundation
import Testing
@testable import DuplicadosCore

/// Analizador falso: cada «foto» es un JSON con medidas, fecha opcional y un vector.
/// Distancia euclídea. Cuenta comparaciones y extracciones simultáneas.
final class FakeAnalyzer: PhotoAnalyzing, @unchecked Sendable {
    struct Spec: Codable { var w: Int; var h: Int; var date: Date?; var v: [Double] }
    private let lock = NSLock()
    private(set) var comparisons = 0
    private(set) var maxConcurrent = 0
    private var running = 0
    var delay: Duration = .zero

    static func data(w: Int, h: Int, date: Date? = nil, v: [Double]) -> Data {
        let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601
        return try! e.encode(Spec(w: w, h: h, date: date, v: v))
    }
    func spec(_ url: URL) throws -> Spec {
        let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601
        return try d.decode(Spec.self, from: Data(contentsOf: url))
    }
    func info(for url: URL) throws -> ImageInfo {
        let s = try spec(url)
        return ImageInfo(pixelWidth: s.w, pixelHeight: s.h, captureDate: s.date)
    }
    func featurePrint(for url: URL, maxPixelSize: Int) async throws -> [Double] {
        lock.withLock { running += 1; maxConcurrent = max(maxConcurrent, running) }
        defer { lock.withLock { running -= 1 } }
        if delay > .zero { try await Task.sleep(for: delay) }
        return try spec(url).v
    }
    func distance(_ a: [Double], _ b: [Double]) throws -> Double {
        lock.withLock { comparisons += 1 }
        return sqrt(zip(a, b).map { ($0 - $1) * ($0 - $1) }.reduce(0, +))
    }
}

@Suite struct SimilarFinderTests {
    let day: TimeInterval = 86_400
    let t0 = Date(timeIntervalSince1970: 1_780_000_000)

    func photo(_ sb: Sandbox, _ path: String, w: Int = 4000, h: Int = 3000, date: Date? = nil, v: [Double]) throws {
        try sb.write(path, FakeAnalyzer.data(w: w, h: h, date: date, v: v))
    }
    func names(_ g: SimilarGroup) -> [String] { g.photos.map { $0.record.url.lastPathComponent }.sorted() }
    func find(_ sb: Sandbox, _ fake: FakeAnalyzer, concurrency: Int = 3) async throws -> SimilarScanResult {
        try await SimilarPhotoFinder(analyzer: fake, options: SimilarOptions(maximumDistance: 1.0),
                                     concurrency: concurrency).find(in: [sb.root])
    }

    @Test func agrupaSegunElUmbral() async throws {
        let sb = try Sandbox()
        try photo(sb, "a.jpg", v: [0.0]); try photo(sb, "b.jpg", v: [0.1]); try photo(sb, "c.jpg", v: [0.5])
        let r = try await find(sb, FakeAnalyzer())
        #expect(r.groups(threshold: 0.2).map(names) == [["a.jpg", "b.jpg"]])
        #expect(r.groups(threshold: 0.6).map(names) == [["a.jpg", "b.jpg", "c.jpg"]])
        #expect(r.groups(threshold: 0.05).isEmpty)
    }

    @Test func noComparaFotosDeFormaDistinta() async throws {
        let sb = try Sandbox()
        try photo(sb, "panoramica.jpg", w: 6000, h: 2000, v: [0])
        try photo(sb, "cuadrada.jpg", w: 3000, h: 3000, v: [0])
        let fake = FakeAnalyzer()
        let r = try await find(sb, fake)
        #expect(r.groups(threshold: 1).isEmpty)
        #expect(fake.comparisons == 0)
    }

    @Test func laOrientacionNoCambiaLaForma() async throws {
        let sb = try Sandbox()
        try photo(sb, "horizontal.jpg", w: 4000, h: 3000, v: [0])
        try photo(sb, "vertical.jpg", w: 3000, h: 4000, v: [0])
        let r = try await find(sb, FakeAnalyzer())
        #expect(r.groups(threshold: 0.1).count == 1)
    }

    @Test func fechasLejanasNoSeComparanPeroSinFechaSi() async throws {
        let sb = try Sandbox()
        try photo(sb, "lunes.jpg", date: t0, v: [0])
        try photo(sb, "jueves.jpg", date: t0 + 3 * day, v: [0])
        try photo(sb, "whatsapp.jpg", date: nil, v: [0])   // copia que perdió la fecha EXIF
        let r = try await find(sb, FakeAnalyzer())
        let g = try #require(r.groups(threshold: 0.1).first)
        // lunes–jueves no se comparan, pero los dos se unen a través de la copia sin fecha.
        #expect(names(g) == ["jueves.jpg", "lunes.jpg", "whatsapp.jpg"])
        #expect(!r.edges.contains { Set([$0.a, $0.b].map { URL(fileURLWithPath: $0).lastPathComponent }) == ["lunes.jpg", "jueves.jpg"] })
    }

    @Test func elNumeroDeComparacionesEstaAcotado() async throws {
        let sb = try Sandbox()
        let shapes = [(4000, 3000), (3000, 3000), (6000, 2000), (1920, 1080)]
        for i in 0..<400 {
            let (w, h) = shapes[i % 4]
            try photo(sb, "f\(i).jpg", w: w, h: h, date: t0 + Double(i / 4) * day, v: [Double(i)])
        }
        let fake = FakeAnalyzer()
        _ = try await find(sb, fake)
        #expect(fake.comparisons < 2_000, "comparaciones: \(fake.comparisons) de 79 800 posibles")
    }

    @Test func noAgrupaUnRawConSuJpegGemelo() async throws {
        let sb = try Sandbox()
        try photo(sb, "dia/IMG_0001.CR2", v: [0])
        try photo(sb, "dia/IMG_0001.JPG", v: [0])
        try photo(sb, "copias/IMG_0001.JPG", v: [0])
        let r = try await find(sb, FakeAnalyzer())
        #expect(!r.edges.contains { e in
            let p = Set([e.a, e.b])
            return p.allSatisfy { $0.contains("/dia/") }
        })
        #expect(r.groups(threshold: 0.1).count == 1)   // las dos JPG sí, y la CR2 a través de la copia
    }

    @Test func ignoraLoQueNoEsFotoYLasFototecas() async throws {
        let sb = try Sandbox()
        try photo(sb, "a.jpg", v: [0])
        try photo(sb, "notas.txt", v: [0])
        try photo(sb, "Fotos.photoslibrary/originals/a.jpg", v: [0])
        let r = try await find(sb, FakeAnalyzer())
        #expect(r.photos.count == 1)
        #expect(r.skipped.contains { $0.reason == .photosLibrary })
    }

    @Test func unaFotoIlegibleSeInformaYNoParaElAnalisis() async throws {
        let sb = try Sandbox()
        try photo(sb, "a.jpg", v: [0]); try photo(sb, "b.jpg", v: [0])
        try sb.write("rota.jpg", "esto no es una foto")
        let r = try await find(sb, FakeAnalyzer())
        #expect(r.unreadable.count == 1)
        #expect(r.groups(threshold: 0.1).count == 1)
    }

    @Test func lasFotosAgrupablesLlevanHuellaParaVerificarAntesDeMover() async throws {
        let sb = try Sandbox()
        try photo(sb, "a.jpg", v: [0]); try photo(sb, "b.jpg", v: [0.05]); try photo(sb, "sola.jpg", w: 100, h: 900, v: [9])
        let r = try await find(sb, FakeAnalyzer())
        let g = try #require(r.groups(threshold: 0.1).first)
        for p in g.photos {
            #expect(p.sha256 == (try FileHasher.sha256(of: p.record.url)))
        }
        #expect(r.photos.first { $0.record.url.lastPathComponent == "sola.jpg" }?.sha256 == nil)
    }

    @Test func respetaElLimiteDeAnalisisSimultaneos() async throws {
        let sb = try Sandbox()
        for i in 0..<12 { try photo(sb, "f\(i).jpg", v: [Double(i)]) }
        let fake = FakeAnalyzer(); fake.delay = .milliseconds(20)
        _ = try await find(sb, fake, concurrency: 2)
        #expect(fake.maxConcurrent <= 2)
        #expect(fake.maxConcurrent >= 1)
    }

    @Test func seCancela() async throws {
        let sb = try Sandbox()
        for i in 0..<40 { try photo(sb, "f\(i).jpg", v: [Double(i)]) }
        let fake = FakeAnalyzer(); fake.delay = .milliseconds(50)
        let task = Task { try await find(sb, fake, concurrency: 2) }
        try await Task.sleep(for: .milliseconds(120))
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
    }

    @Test func unaCopiaAmpliadaYMasComprimidaNoGanaAlOriginal() async throws {
        let sb = try Sandbox()
        // Original 1355², archivo pesado; copia ampliada a 1600² (1,39× píxeles) pero mucho más ligera.
        try photo(sb, "original.jpg", w: 1355, h: 1355, v: [0] + Array(repeating: 0, count: 300))
        try photo(sb, "ampliada.jpg", w: 1600, h: 1600, v: [0.01])
        let r = try await find(sb, FakeAnalyzer())
        let g = try #require(r.groups(threshold: 0.1).first)
        #expect(SimilarKeeperRule.highestResolution.keeper(in: g).record.url.lastPathComponent == "original.jpg")
    }

    @Test func unaReducidaDeVerdadPierdeAunqueSeaMasPesada() async throws {
        let sb = try Sandbox()
        try photo(sb, "original.jpg", w: 4000, h: 3000, v: [0])
        try photo(sb, "reducida.jpg", w: 1600, h: 1200, v: [0.01] + Array(repeating: 0, count: 300))
        let r = try await find(sb, FakeAnalyzer())
        let g = try #require(r.groups(threshold: 0.1).first)
        #expect(SimilarKeeperRule.highestResolution.keeper(in: g).record.url.lastPathComponent == "original.jpg")
    }

    @Test func seQuedaLaDeMayorResolucionYDespuesLaMasPesada() async throws {
        let sb = try Sandbox()
        try photo(sb, "pequena.jpg", w: 2000, h: 1500, v: [0])
        try photo(sb, "grande.jpg", w: 4000, h: 3000, v: [0.01])
        try photo(sb, "grande-recomprimida.jpg", w: 4000, h: 3000, v: [0.02, 0])   // más bytes, mismas medidas
        let r = try await find(sb, FakeAnalyzer())
        let g = try #require(r.groups(threshold: 0.1).first)
        #expect(SimilarKeeperRule.highestResolution.keeper(in: g).record.url.lastPathComponent == "grande-recomprimida.jpg")
    }
}
