import Foundation

/// Mueve un archivo a la Papelera y devuelve dónde ha quedado.
public protocol Trasher: Sendable {
    func trash(_ url: URL) throws -> URL
}

/// La Papelera de macOS. En discos externos usa su carpeta `.Trashes`; si el disco no tiene Papelera
/// (red, solo lectura, NTFS), falla y el archivo se queda donde estaba: nunca se borra directamente.
public struct SystemTrasher: Trasher {
    public init() {}
    public func trash(_ url: URL) throws -> URL {
        var result: NSURL?
        try FileManager.default.trashItem(at: url, resultingItemURL: &result)
        guard let moved = result as URL? else {
            throw CocoaError(.fileWriteUnknown, userInfo: [NSLocalizedDescriptionKey: String(localized: "La Papelera no devolvió la nueva ruta")])
        }
        return moved
    }
}

public struct TrashEntry: Codable, Sendable, Hashable {
    public let originalPath: String
    public let trashedPath: String
    public let size: Int64
    /// Bytes que se liberan de verdad (menos que `size` si era un clon APFS).
    public let freed: Int64
    public let hash: String
    public let keeperPath: String
    public var restored: Bool
    /// `nil` en registros anteriores a la fase 4: idénticos.
    public var kind: Kind?

    public enum Kind: String, Codable, Sendable { case exact, similar }

    public init(originalPath: String, trashedPath: String, size: Int64, freed: Int64, hash: String,
                keeperPath: String, restored: Bool, kind: Kind? = nil) {
        self.originalPath = originalPath
        self.trashedPath = trashedPath
        self.size = size
        self.freed = freed
        self.hash = hash
        self.keeperPath = keeperPath
        self.restored = restored
        self.kind = kind
    }
}

public struct TrashBatch: Codable, Sendable, Identifiable, Hashable {
    public let id: UUID
    public let date: Date
    public var entries: [TrashEntry]

    public var freedBytes: Int64 { entries.filter { !$0.restored }.reduce(0) { $0 + $1.freed } }
    public var isFullyRestored: Bool { entries.allSatisfy(\.restored) }
}

public struct TrashOutcome: Sendable {
    /// `nil` si no se movió nada.
    public let batch: TrashBatch?
    public let failures: [ScanError]
}

/// Registro de lo movido a la Papelera, en JSON.
public struct TrashLog: Sendable {
    public let fileURL: URL

    public init(fileURL: URL) { self.fileURL = fileURL }

    /// ~/Library/Application Support/Duplicados/registro.json
    public static var standard: TrashLog {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return TrashLog(fileURL: base.appendingPathComponent("Duplicados/registro.json"))
    }

    /// Para mostrar: si el registro no se puede leer, devuelve vacío (no se usa para escribir).
    public func load() -> [TrashBatch] {
        (try? loadChecked()) ?? []
    }

    enum LoadError: Error { case damaged }

    /// Vacío solo si el archivo no existe. Si existe y no se puede leer o decodificar, lanza error.
    func loadChecked() throws -> [TrashBatch] {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return [] }
        let data = try Data(contentsOf: fileURL)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        do { return try decoder.decode([TrashBatch].self, from: data) } catch { throw LoadError.damaged }
    }

    public func save(_ batches: [TrashBatch]) throws {
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(batches).write(to: fileURL, options: .atomic)
    }

    /// Lee, cambia y guarda. Si el registro está dañado, lo aparta con otro nombre (no se pisa)
    /// y empieza uno nuevo; devuelve un aviso con la ruta de la copia.
    @discardableResult
    func update(_ change: (inout [TrashBatch]) -> Void) throws -> String? {
        var notice: String?
        var batches: [TrashBatch]
        do {
            batches = try loadChecked()
        } catch LoadError.damaged {
            let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "")
            let backup = fileURL.deletingLastPathComponent()
                .appendingPathComponent("\(fileURL.lastPathComponent).dañado-\(stamp)-\(UUID().uuidString.prefix(6))")
            try FileManager.default.moveItem(at: fileURL, to: backup)
            notice = String(localized: "El registro estaba dañado; se ha guardado aparte en \(backup.path) y se ha empezado uno nuevo.")
            batches = []
        }
        change(&batches)
        try save(batches)
        return notice
    }
}

/// Mueve duplicados a la Papelera después de comprobar que siguen siendo idénticos, y los restaura.
public struct DuplicateRemover: Sendable {
    public let trasher: any Trasher
    public let log: TrashLog

    public init(trasher: any Trasher = SystemTrasher(), log: TrashLog = .standard) {
        self.trasher = trasher
        self.log = log
    }

    @concurrent public func moveToTrash(_ plan: [(group: DuplicateGroup, keeper: FileRecord)]) async -> TrashOutcome {
        var batch = TrashBatch(id: UUID(), date: Date(), entries: [])
        var failures: [ScanError] = []

        groups: for (group, keeper) in plan {
            if Task.isCancelled { break }
            // 1. El que se queda: sigue en su sitio (mismo inode, tamaño y fecha) y con el mismo contenido.
            guard Self.isUnchanged(keeper),
                  (try? FileHasher.sha256(of: keeper.url)) == group.hash,
                  Self.isUnchanged(keeper)
            else {
                failures.append(ScanError(path: keeper.path,
                                          message: String(localized: "El archivo que se queda ya no está o ha cambiado; no se ha movido nada de este grupo.")))
                continue
            }
            let keeperID = PhysicalID(keeper)
            var moved: [TrashEntry] = []
            for file in group.files where file != keeper {
                if Task.isCancelled { break }
                // Un enlace duro del que se queda no ocupa espacio extra: se deja.
                if PhysicalID(file) == keeperID { continue }
                // 2. La copia sigue siendo idéntica byte a byte y no ha cambiado mientras se leía.
                guard let before = Snapshot(path: file.path),
                      (try? FileHasher.sha256(of: file.url)) == group.hash,
                      Snapshot(path: file.path) == before
                else {
                    failures.append(ScanError(path: file.path,
                                              message: String(localized: "Ha cambiado o ya no está desde la búsqueda; no se ha movido.")))
                    continue
                }
                // 3. Justo antes de mover: el que se queda sigue ahí. Si no, se para el grupo.
                guard Self.isUnchanged(keeper) else {
                    failures.append(ScanError(path: keeper.path,
                                              message: String(localized: "El archivo que se queda ha cambiado durante el movimiento; se ha parado este grupo.")))
                    break
                }
                do {
                    let trashed = try trasher.trash(file.url)
                    moved.append(TrashEntry(
                        originalPath: file.path, trashedPath: trashed.path, size: file.size,
                        freed: min(file.privateSize ?? file.size, file.size), hash: group.hash,
                        keeperPath: keeper.path, restored: false))
                } catch {
                    failures.append(ScanError(path: file.path, message: error.localizedDescription))
                }
            }
            guard !moved.isEmpty else { continue }
            batch.entries += moved
            // 4. El registro se guarda tras cada grupo: si la app se cierra a mitad, lo movido se puede deshacer.
            do {
                let snapshot = batch
                if let notice = try log.update({ batches in
                    if let i = batches.firstIndex(where: { $0.id == snapshot.id }) { batches[i] = snapshot }
                    else { batches.append(snapshot) }
                }) {
                    failures.append(ScanError(path: log.fileURL.path, message: notice))
                }
            } catch {
                failures.append(ScanError(path: log.fileURL.path,
                                          message: String(localized: "No se pudo guardar el registro: \(error.localizedDescription). Se ha parado para no mover nada sin poder deshacerlo; lo ya movido está en la Papelera.")))
                break groups
            }
        }

        return TrashOutcome(batch: batch.entries.isEmpty ? nil : batch, failures: failures)
    }

    /// Devuelve a su sitio lo que siga en la Papelera. No pisa nada que ya exista en la ruta original.
    @concurrent public func restore(_ batchID: UUID) async -> [ScanError] {
        var failures: [ScanError] = []
        let fm = FileManager.default
        do {
            let notice = try log.update { batches in
                guard let b = batches.firstIndex(where: { $0.id == batchID }) else {
                    failures.append(ScanError(path: log.fileURL.path,
                                              message: String(localized: "Ese movimiento no está en el registro; no se ha restaurado nada.")))
                    return
                }
                for i in batches[b].entries.indices where !batches[b].entries[i].restored {
                    let entry = batches[b].entries[i]
                    let original = URL(fileURLWithPath: entry.originalPath)
                    if Snapshot(path: entry.originalPath, followRegularOnly: false) != nil {
                        failures.append(ScanError(path: entry.originalPath,
                                                  message: String(localized: "Ya hay un archivo con ese nombre; el de la Papelera se queda allí.")))
                        continue
                    }
                    guard let inTrash = Snapshot(path: entry.trashedPath) else {
                        failures.append(ScanError(path: entry.originalPath, message: String(localized: "Ya no está en la Papelera.")))
                        continue
                    }
                    // Lo que hay en la Papelera tiene que ser lo que se movió (otro archivo puede ocupar esa ruta).
                    guard inTrash.size == entry.size,
                          (try? FileHasher.sha256(of: URL(fileURLWithPath: entry.trashedPath))) == entry.hash
                    else {
                        failures.append(ScanError(path: entry.originalPath,
                                                  message: String(localized: "El archivo de la Papelera no es el que se movió; no se ha restaurado.")))
                        continue
                    }
                    do {
                        try fm.createDirectory(at: original.deletingLastPathComponent(), withIntermediateDirectories: true)
                        try fm.moveItem(at: URL(fileURLWithPath: entry.trashedPath), to: original)
                        batches[b].entries[i].restored = true
                    } catch {
                        failures.append(ScanError(path: entry.originalPath, message: error.localizedDescription))
                    }
                }
            }
            if let notice { failures.append(ScanError(path: log.fileURL.path, message: notice)) }
        } catch {
            failures.append(ScanError(path: log.fileURL.path, message: String(localized: "No se pudo actualizar el registro: \(error.localizedDescription)")))
        }
        return failures
    }

    /// Consulta el disco en este momento (lstat), sin la caché de propiedades de URL de Foundation,
    /// que puede decir que un archivo borrado sigue ahí. Exige el mismo archivo físico, tamaño y fecha.
    static func isUnchanged(_ file: FileRecord) -> Bool {
        guard let now = Snapshot(path: file.path),
              now.device == file.device, now.inode == file.inode, now.size == file.size
        else { return false }
        guard let then = file.modificationDate else { return true }
        return abs(now.modified.timeIntervalSince(then)) < 1
    }
}

/// Estado de un archivo en disco en un instante, leído con lstat (sin seguir enlaces simbólicos).
struct Snapshot: Equatable {
    let device: Int64
    let inode: UInt64
    let size: Int64
    let modified: Date

    /// `nil` si no existe o, con `followRegularOnly`, si no es un archivo normal.
    init?(path: String, followRegularOnly: Bool = true) {
        var st = stat()
        guard lstat(path, &st) == 0 else { return nil }
        if followRegularOnly && (st.st_mode & S_IFMT) != S_IFREG { return nil }
        device = Int64(st.st_dev)
        inode = UInt64(st.st_ino)
        size = Int64(st.st_size)
        modified = Date(timeIntervalSince1970: TimeInterval(st.st_mtimespec.tv_sec)
                        + TimeInterval(st.st_mtimespec.tv_nsec) / 1_000_000_000)
    }
}
