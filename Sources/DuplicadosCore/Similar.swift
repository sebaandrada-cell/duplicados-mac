import Foundation

/// Medidas y fecha de una foto, leídas sin decodificar la imagen completa.
public struct ImageInfo: Sendable, Hashable {
    public let pixelWidth: Int
    public let pixelHeight: Int
    public let captureDate: Date?

    public init(pixelWidth: Int, pixelHeight: Int, captureDate: Date?) {
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.captureDate = captureDate
    }

    public var pixels: Int { pixelWidth * pixelHeight }

    /// Relación lado largo / lado corto: igual en horizontal y en vertical.
    var aspect: Double {
        let long = max(pixelWidth, pixelHeight), short = max(1, min(pixelWidth, pixelHeight))
        return Double(long) / Double(short)
    }
}

/// Lo que necesita el buscador de fotos parecidas. La versión real (`VisionAnalyzer`) usa ImageIO y Vision.
public protocol PhotoAnalyzing: Sendable {
    associatedtype Print: Sendable
    func info(for url: URL) throws -> ImageInfo
    func featurePrint(for url: URL, maxPixelSize: Int) async throws -> Print
    func distance(_ a: Print, _ b: Print) throws -> Double
}

public struct SimilarPhoto: Sendable, Hashable, Identifiable {
    public let record: FileRecord
    public let info: ImageInfo
    /// SHA-256 del archivo en el análisis. Solo se calcula para fotos que tienen alguna parecida;
    /// sirve para comprobar antes de mover que no ha cambiado.
    public let sha256: String?
    public var id: String { record.path }
}

/// Dos fotos comparadas y su distancia (0 = idénticas para Vision).
public struct SimilarEdge: Sendable, Hashable {
    public let a: String
    public let b: String
    public let distance: Double
}

public struct SimilarGroup: Sendable, Identifiable {
    /// Ordenadas por ruta.
    public let photos: [SimilarPhoto]
    /// La mayor distancia entre dos fotos enlazadas del grupo.
    public let maxDistance: Double
    /// Cambia si cambian los miembros (por ejemplo al mover el umbral).
    public var id: String { photos.map(\.id).joined(separator: "\n") }
}

public struct SimilarOptions: Sendable {
    /// Solo se guardan las parejas por debajo de esta distancia; el umbral de la interfaz va por debajo.
    public var maximumDistance: Double
    /// Dos fotos con fecha de captura se comparan solo si están a menos de esto. Sin fecha, se comparan siempre.
    public var captureWindow: TimeInterval
    /// Diferencia relativa de proporción (lado largo / corto) para considerar dos fotos de la misma forma.
    public var aspectTolerance: Double
    /// Lado mayor de la miniatura que se analiza.
    public var thumbnailPixelSize: Int
    public var includeHidden: Bool

    public init(maximumDistance: Double, captureWindow: TimeInterval = 24 * 3600,
                aspectTolerance: Double = 0.02, thumbnailPixelSize: Int = 512, includeHidden: Bool = false) {
        self.maximumDistance = maximumDistance
        self.captureWindow = captureWindow
        self.aspectTolerance = aspectTolerance
        self.thumbnailPixelSize = thumbnailPixelSize
        self.includeHidden = includeHidden
    }

    static let rawExtensions: Set<String> = ["dng", "cr2", "cr3", "nef", "nrw", "arw", "raf", "orf", "rw2", "pef", "srw", "x3f"]
    static let imageExtensions: Set<String> = rawExtensions.union(
        ["jpg", "jpeg", "png", "heic", "heif", "tif", "tiff", "gif", "bmp", "webp", "avif", "jxl"])
}

public struct SimilarScanResult: Sendable {
    public let photos: [SimilarPhoto]
    public let edges: [SimilarEdge]
    /// Fotos que no se pudieron leer o analizar (formato no soportado, archivo dañado...).
    public let unreadable: [ScanError]
    public let skipped: [SkippedItem]

    public init(photos: [SimilarPhoto], edges: [SimilarEdge], unreadable: [ScanError], skipped: [SkippedItem]) {
        self.photos = photos
        self.edges = edges
        self.unreadable = unreadable
        self.skipped = skipped
    }

    /// Grupos con las parejas por debajo del umbral (componentes conexas). Barato: se puede llamar
    /// cada vez que se mueve el deslizador. Los grupos más grandes primero.
    public func groups(threshold: Double) -> [SimilarGroup] {
        var parent: [String: String] = [:]
        func root(_ x: String) -> String {
            var r = x
            while let p = parent[r], p != r { r = p }
            var c = x
            while let p = parent[c], p != r { parent[c] = r; c = p }
            return r
        }
        let used = edges.filter { $0.distance <= threshold }
        for e in used {
            parent[e.a] = parent[e.a] ?? e.a
            parent[e.b] = parent[e.b] ?? e.b
            let ra = root(e.a), rb = root(e.b)
            if ra != rb { parent[max(ra, rb)] = min(ra, rb) }
        }
        let byPath = Dictionary(photos.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var members: [String: [SimilarPhoto]] = [:]
        for path in parent.keys {
            if let p = byPath[path] { members[root(path), default: []].append(p) }
        }
        var maxDist: [String: Double] = [:]
        for e in used { maxDist[root(e.a)] = max(maxDist[root(e.a)] ?? 0, e.distance) }
        return members.map { key, photos in
            SimilarGroup(photos: photos.sorted { $0.id < $1.id }, maxDistance: maxDist[key] ?? 0)
        }
        .filter { $0.photos.count > 1 }
        .sorted { ($0.photos.count, $1.id) > ($1.photos.count, $0.id) }
    }

    /// El mismo resultado sin las fotos indicadas (tras moverlas a la Papelera).
    public func removing(paths: Set<String>) -> SimilarScanResult {
        SimilarScanResult(photos: photos.filter { !paths.contains($0.id) },
                          edges: edges.filter { !paths.contains($0.a) && !paths.contains($0.b) },
                          unreadable: unreadable, skipped: skipped)
    }
}

/// Qué foto se propone conservar en cada grupo.
public enum SimilarKeeperRule: String, Sendable, CaseIterable, Identifiable {
    /// La de más resolución; entre las de resolución parecida (menos de 1,5×), la menos comprimida.
    case highestResolution
    case oldest
    public var id: String { rawValue }

    public func keeper(in group: SimilarGroup) -> SimilarPhoto {
        let date: (SimilarPhoto) -> Date = { $0.info.captureDate ?? $0.record.creationDate ?? $0.record.modificationDate ?? .distantFuture }
        switch self {
        case .highestResolution:
            // Candidatas: las que tienen al menos 2/3 de los píxeles de la mayor. Una copia ampliada
            // (más píxeles pero sin más detalle) queda así al nivel del original, y entre ellas gana
            // la menos comprimida (más bytes). Una reducida de verdad (×2 o más) queda fuera.
            let maxPixels = group.photos.map(\.info.pixels).max() ?? 0
            let candidates = group.photos.filter { Double($0.info.pixels) * 1.5 >= Double(maxPixels) }
            return candidates.min { a, b in
                if a.record.size != b.record.size { return a.record.size > b.record.size }
                if a.info.pixels != b.info.pixels { return a.info.pixels > b.info.pixels }
                if date(a) != date(b) { return date(a) < date(b) }
                return a.id < b.id
            }!
        case .oldest:
            return group.photos.min { date($0) != date($1) ? date($0) < date($1) : $0.id < $1.id }!
        }
    }
}

public enum SimilarPhase: Sendable {
    case listing, reading, analyzing, comparing, verifying

    /// Nombre para la interfaz, traducido (Localizable.strings de la app).
    public var title: String {
        switch self {
        case .listing: String(localized: "Buscando fotos")
        case .reading: String(localized: "Leyendo medidas y fechas")
        case .analyzing: String(localized: "Analizando fotos")
        case .comparing: String(localized: "Comparando")
        case .verifying: String(localized: "Preparando la verificación")
        }
    }
}

public struct SimilarProgress: Sendable {
    public let phase: SimilarPhase
    public let processed: Int
    public let total: Int
}

/// Busca fotos parecidas: lista, lee medidas, compara solo fotos de la misma forma y fechas cercanas,
/// analiza con el `analyzer` las que hay que comparar y guarda las parejas por debajo de `maximumDistance`.
public struct SimilarPhotoFinder<Analyzer: PhotoAnalyzing>: Sendable {
    public let analyzer: Analyzer
    public var options: SimilarOptions
    public var concurrency: Int

    public init(analyzer: Analyzer, options: SimilarOptions, concurrency: Int = 3) {
        self.analyzer = analyzer
        self.options = options
        self.concurrency = max(1, concurrency)
    }

    @concurrent public func find(in roots: [URL],
                     progress: @Sendable (SimilarProgress) -> Void = { _ in }) async throws -> SimilarScanResult {
        // 1. Listar imágenes (mismas exclusiones que la búsqueda de idénticos).
        let scanned = try FileScanner(options: ScanOptions(minimumSize: 1, includeHidden: options.includeHidden))
            .scan(roots: roots) { n, _ in progress(SimilarProgress(phase: .listing, processed: n, total: 0)) }
        let files = scanned.files.filter { SimilarOptions.imageExtensions.contains($0.url.pathExtension.lowercased()) }

        // 2. Medidas y fecha de captura.
        var unreadable: [ScanError] = []
        var infos: [(FileRecord, ImageInfo)] = []
        for (i, file) in files.enumerated() {
            try Task.checkCancellation()
            do { infos.append((file, try analyzer.info(for: file.url))) }
            catch { unreadable.append(ScanError(path: file.path, message: String(localized: "No se puede leer como imagen."))) }
            if i % 100 == 0 { progress(SimilarProgress(phase: .reading, processed: i, total: files.count)) }
        }

        // 3. Parejas candidatas: misma forma y (sin fecha o fechas cercanas), sin RAW+JPEG gemelos.
        let pairs = candidatePairs(infos.map { (path: $0.0.path, info: $0.1) })

        // 4. Analizar solo las fotos que aparecen en alguna pareja.
        let needed = Set(pairs.flatMap { [$0.0, $0.1] })
        let prints = try await analyze(paths: needed.sorted(), progress: progress, unreadable: &unreadable)

        // 5. Comparar.
        var edges: [SimilarEdge] = []
        for (i, (a, b)) in pairs.enumerated() {
            if i % 500 == 0 {
                try Task.checkCancellation()
                progress(SimilarProgress(phase: .comparing, processed: i, total: pairs.count))
            }
            guard let pa = prints[a], let pb = prints[b], let d = try? analyzer.distance(pa, pb),
                  d <= options.maximumDistance else { continue }
            edges.append(SimilarEdge(a: a, b: b, distance: d))
        }

        // 6. Huella de las fotos que tienen alguna parecida, para verificar antes de mover.
        let inEdges = Set(edges.flatMap { [$0.a, $0.b] })
        var photos: [SimilarPhoto] = []
        for (n, (record, info)) in infos.enumerated() {
            var hash: String?
            if inEdges.contains(record.path) {
                try Task.checkCancellation()
                hash = try? FileHasher.sha256(of: record.url)
                progress(SimilarProgress(phase: .verifying, processed: n, total: infos.count))
            }
            photos.append(SimilarPhoto(record: record.withPrivateSize(), info: info, sha256: hash))
        }
        return SimilarScanResult(photos: photos, edges: edges, unreadable: unreadable, skipped: scanned.skipped)
    }

    func candidatePairs(_ items: [(path: String, info: ImageInfo)]) -> [(String, String)] {
        let sorted = items.sorted { $0.info.aspect < $1.info.aspect }
        var pairs: [(String, String)] = []
        // Grupos de forma parecida: cadenas de proporciones consecutivas dentro de la tolerancia.
        var start = 0
        while start < sorted.count {
            var end = start + 1
            while end < sorted.count,
                  sorted[end].info.aspect - sorted[end - 1].info.aspect <= options.aspectTolerance * sorted[end - 1].info.aspect {
                end += 1
            }
            let cluster = Array(sorted[start..<end])
            let dated = cluster.filter { $0.info.captureDate != nil }.sorted { $0.info.captureDate! < $1.info.captureDate! }
            let undated = cluster.filter { $0.info.captureDate == nil }
            // Con fecha: ventana deslizante por fecha.
            for i in dated.indices {
                var j = i + 1
                while j < dated.count,
                      dated[j].info.captureDate!.timeIntervalSince(dated[i].info.captureDate!) <= options.captureWindow {
                    pairs.append((dated[i].path, dated[j].path)); j += 1
                }
            }
            // Sin fecha: con todas las de su forma.
            for (i, u) in undated.enumerated() {
                for other in dated { pairs.append((u.path, other.path)) }
                for other in undated[(i + 1)...] { pairs.append((u.path, other.path)) }
            }
            start = end
        }
        return pairs.filter { !Self.areRawJpegTwins($0.0, $0.1) }
    }

    /// Mismo nombre en la misma carpeta, una RAW y la otra no: es la misma foto en dos formatos.
    static func areRawJpegTwins(_ a: String, _ b: String) -> Bool {
        let ua = URL(fileURLWithPath: a), ub = URL(fileURLWithPath: b)
        guard ua.deletingLastPathComponent() == ub.deletingLastPathComponent(),
              ua.deletingPathExtension().lastPathComponent.lowercased() == ub.deletingPathExtension().lastPathComponent.lowercased()
        else { return false }
        let ra = SimilarOptions.rawExtensions.contains(ua.pathExtension.lowercased())
        let rb = SimilarOptions.rawExtensions.contains(ub.pathExtension.lowercased())
        return ra != rb
    }

    private func analyze(paths: [String], progress: @Sendable (SimilarProgress) -> Void,
                         unreadable: inout [ScanError]) async throws -> [String: Analyzer.Print] {
        var prints: [String: Analyzer.Print] = [:]
        let size = options.thumbnailPixelSize
        let analyzer = self.analyzer
        try await withThrowingTaskGroup(of: (String, Analyzer.Print?).self) { group in
            var iterator = paths.makeIterator()
            func addNext() -> Bool {
                guard let path = iterator.next() else { return false }
                group.addTask {
                    try Task.checkCancellation()
                    do {
                        return (path, try await analyzer.featurePrint(for: URL(fileURLWithPath: path), maxPixelSize: size))
                    } catch is CancellationError {
                        throw CancellationError()
                    } catch {
                        return (path, nil)
                    }
                }
                return true
            }
            for _ in 0..<concurrency { if !addNext() { break } }
            var done = 0
            while let (path, print) = try await group.next() {
                if let print { prints[path] = print }
                else { unreadable.append(ScanError(path: path, message: String(localized: "No se pudo analizar la imagen."))) }
                done += 1
                if done % 20 == 0 || done == paths.count {
                    progress(SimilarProgress(phase: .analyzing, processed: done, total: paths.count))
                }
                _ = addNext()
            }
        }
        try Task.checkCancellation()
        return prints
    }
}

/// Valores por defecto medidos con Vision en macOS 27.2 el 28/11/2026, con 24 fotos reales de catálogo:
/// - copias tipo WhatsApp (≤1600 px, JPEG 70 %): mediana 0,007, máximo 0,21
/// - HEIC al 50 %: mediana 0,03, máximo 0,28
/// - muy degradadas (40 % del tamaño, JPEG 40 %): mediana 0,21, máximo 0,62
/// - fotos distintas: mediana 1,29, el 95 % por encima de 0,65
/// Ojo: con imágenes sintéticas (formas planas) la escala es otra; no sirven para calibrar.
public enum SimilarDefaults {
    /// Umbral inicial del deslizador.
    public static let threshold: Double = 0.35
    /// Tope del deslizador y del análisis: por encima no se guardan parejas.
    public static let maximumDistance: Double = 1.0
}
