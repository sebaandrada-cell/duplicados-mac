import Foundation

/// Un archivo encontrado durante el escaneo.
public struct FileRecord: Sendable, Hashable {
    public let url: URL
    public let size: Int64
    /// Identificador físico: dos registros con el mismo (device, inode) son enlaces duros al mismo archivo.
    public let device: Int64
    public let inode: UInt64
    public let creationDate: Date?
    public let modificationDate: Date?
    /// Bytes que solo pertenecen a este archivo (APFS). Si es un clon, puede ser 0.
    /// `nil` si el sistema de archivos no lo informa.
    public let privateSize: Int64?
    /// Número de enlaces duros del inode (1 en un archivo normal).
    public let linkCount: Int

    public var path: String { url.path }

    /// Copia con los bytes privados APFS leídos del disco (solo se hace para los duplicados).
    func withPrivateSize() -> FileRecord {
        FileRecord(url: url, size: size, device: device, inode: inode, creationDate: creationDate,
                   modificationDate: modificationDate, privateSize: FileScanner.privateSize(path: path),
                   linkCount: linkCount)
    }

    public init(url: URL, size: Int64, device: Int64, inode: UInt64,
                creationDate: Date?, modificationDate: Date?, privateSize: Int64?, linkCount: Int = 1) {
        self.url = url
        self.size = size
        self.device = device
        self.inode = inode
        self.creationDate = creationDate
        self.modificationDate = modificationDate
        self.privateSize = privateSize
        self.linkCount = linkCount
    }
}

/// Grupo de archivos con el mismo contenido (mismo SHA-256).
public struct DuplicateGroup: Sendable, Identifiable {
    public init(hash: String, size: Int64, files: [FileRecord]) {
        self.hash = hash
        self.size = size
        self.files = files
    }

    public var id: String { hash }
    public let hash: String
    public let size: Int64
    public let files: [FileRecord]

    /// Bytes que se recuperarían dejando un solo archivo físico.
    /// - Los enlaces duros al mismo inode cuentan como un único archivo.
    /// - Los clones APFS solo liberan sus bytes privados.
    public func reclaimableBytes(keeping keeper: FileRecord) -> Int64 {
        let keeperID = PhysicalID(keeper)
        let linksInGroup = Dictionary(grouping: files, by: PhysicalID.init).mapValues(\.count)
        var seen: Set<PhysicalID> = [keeperID]
        var total: Int64 = 0
        for file in files {
            let pid = PhysicalID(file)
            guard !seen.contains(pid) else { continue }
            seen.insert(pid)
            // Si el inode tiene enlaces duros fuera del grupo, quitarlos de aquí no libera nada.
            guard file.linkCount <= (linksInGroup[pid] ?? 1) else { continue }
            total += file.privateSize.map { min($0, size) } ?? size
        }
        return total
    }

    /// Cuántos archivos físicos distintos hay (descontando enlaces duros).
    public var physicalCount: Int {
        Set(files.map(PhysicalID.init)).count
    }
}

struct PhysicalID: Hashable {
    let device: Int64
    let inode: UInt64
    init(_ f: FileRecord) { device = f.device; inode = f.inode }
}

/// Progreso del escaneo, para la interfaz o la terminal.
public enum ScanPhase: Sendable {
    case listing, partialHash, fullHash, done

    /// Nombre para la interfaz, traducido (Localizable.strings de la app).
    public var title: String {
        switch self {
        case .listing: String(localized: "Listando archivos")
        case .partialHash: String(localized: "Comparando inicios")
        case .fullHash: String(localized: "Comparando contenido completo")
        case .done: String(localized: "Terminado")
        }
    }
}

public struct ScanProgress: Sendable {
    public let phase: ScanPhase
    public let processed: Int
    public let total: Int
    public let currentPath: String?
}

public struct ScanOptions: Sendable {
    /// Archivos más pequeños se ignoran (por defecto 1 byte: se ignoran los vacíos).
    public var minimumSize: Int64 = 1
    /// Incluir archivos y carpetas ocultos (que empiezan por punto).
    public var includeHidden: Bool = false
    /// Bytes del inicio que se comparan antes del hash completo.
    public var partialHashBytes: Int = 64 * 1024

    public init(minimumSize: Int64 = 1, includeHidden: Bool = false, partialHashBytes: Int = 64 * 1024) {
        self.minimumSize = minimumSize
        self.includeHidden = includeHidden
        self.partialHashBytes = partialHashBytes
    }
}

public struct ScanResult: Sendable {
    public let groups: [DuplicateGroup]
    public let filesScanned: Int
    /// Rutas excluidas a propósito (fototecas de Fotos, carpetas del sistema...).
    public let skipped: [SkippedItem]
    /// Archivos que no se pudieron leer.
    public let errors: [ScanError]

    public init(groups: [DuplicateGroup], filesScanned: Int, skipped: [SkippedItem], errors: [ScanError]) {
        self.groups = groups
        self.filesScanned = filesScanned
        self.skipped = skipped
        self.errors = errors
    }

    /// El mismo resultado sin los archivos indicados; los grupos que se quedan con una sola copia física desaparecen.
    public func removing(paths: Set<String>) -> ScanResult {
        let remaining = groups.compactMap { g -> DuplicateGroup? in
            let files = g.files.filter { !paths.contains($0.path) }
            let group = DuplicateGroup(hash: g.hash, size: g.size, files: files)
            return group.physicalCount > 1 ? group : nil
        }
        return ScanResult(groups: remaining, filesScanned: filesScanned, skipped: skipped, errors: errors)
    }
}

public struct SkippedItem: Sendable, Hashable {
    public enum Reason: String, Sendable {
        case photosLibrary = "Fototeca de Fotos (usa el álbum Duplicados de la app Fotos)"
        case systemFolder = "Carpeta del sistema"
        case package = "Paquete o biblioteca"
    }
    public let path: String
    public let reason: Reason
}

public struct ScanError: Sendable, Hashable {
    public let path: String
    public let message: String
}
