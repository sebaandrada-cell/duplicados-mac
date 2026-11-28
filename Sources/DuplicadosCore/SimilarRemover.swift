import Foundation

/// Lo que se mueve de un grupo de fotos parecidas: solo las que el usuario ha marcado.
public struct SimilarPlanItem: Sendable {
    public let group: SimilarGroup
    public let keeper: SimilarPhoto
    public let toTrash: [SimilarPhoto]

    public init(group: SimilarGroup, keeper: SimilarPhoto, toTrash: [SimilarPhoto]) {
        self.group = group
        self.keeper = keeper
        self.toTrash = toTrash
    }
}

/// Mueve fotos parecidas a la Papelera. No son idénticas, así que la comprobación es otra: la que se
/// queda y cada foto marcada tienen que seguir exactamente como en el análisis (mismo archivo,
/// tamaño, fecha y SHA-256). Usa el mismo registro que los idénticos, así que Deshacer e Historial valen.
public struct SimilarRemover: Sendable {
    public let trasher: any Trasher
    public let log: TrashLog

    public init(trasher: any Trasher = SystemTrasher(), log: TrashLog = .standard) {
        self.trasher = trasher
        self.log = log
    }

    @concurrent public func moveToTrash(_ plan: [SimilarPlanItem]) async -> TrashOutcome {
        var batch = TrashBatch(id: UUID(), date: Date(), entries: [])
        var failures: [ScanError] = []

        groups: for item in plan {
            if Task.isCancelled { break }
            let keeper = item.keeper
            let members = Set(item.group.photos.map(\.id))
            // El plan tiene que tener sentido: la que se queda es del grupo y no está entre las marcadas.
            guard members.contains(keeper.id), !item.toTrash.contains(where: { $0.id == keeper.id }),
                  item.toTrash.allSatisfy({ members.contains($0.id) })
            else {
                failures.append(ScanError(path: keeper.id,
                                          message: String(localized: "Plan incoherente (la que se queda está marcada o hay fotos de otro grupo); no se ha movido nada de este grupo.")))
                continue
            }
            // La que se queda: igual que en el análisis.
            guard Self.isIntact(keeper) else {
                failures.append(ScanError(path: keeper.id,
                                          message: String(localized: "La foto que se queda ya no está o ha cambiado; no se ha movido nada de este grupo.")))
                continue
            }
            var moved: [TrashEntry] = []
            for photo in item.toTrash {
                if Task.isCancelled { break }
                guard Self.isIntact(photo), let hash = photo.sha256 else {
                    failures.append(ScanError(path: photo.id, message: String(localized: "Ha cambiado o ya no está desde el análisis; no se ha movido.")))
                    continue
                }
                guard DuplicateRemover.isUnchanged(keeper.record) else {
                    failures.append(ScanError(path: keeper.id,
                                              message: String(localized: "La foto que se queda ha cambiado durante el movimiento; se ha parado este grupo.")))
                    break
                }
                do {
                    let trashed = try trasher.trash(photo.record.url)
                    moved.append(TrashEntry(
                        originalPath: photo.id, trashedPath: trashed.path, size: photo.record.size,
                        freed: min(photo.record.privateSize ?? photo.record.size, photo.record.size),
                        hash: hash, keeperPath: keeper.id, restored: false, kind: .similar))
                } catch {
                    failures.append(ScanError(path: photo.id, message: error.localizedDescription))
                }
            }
            guard !moved.isEmpty else { continue }
            batch.entries += moved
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
                                          message: String(localized: "No se pudo guardar el registro: \(error.localizedDescription). Se ha parado para no mover nada sin poder deshacerlo.")))
                break groups
            }
        }
        return TrashOutcome(batch: batch.entries.isEmpty ? nil : batch, failures: failures)
    }

    /// Mismo archivo físico, tamaño y fecha que en el análisis, y el mismo contenido (SHA-256),
    /// comprobado con lstat antes y después de leerlo.
    static func isIntact(_ photo: SimilarPhoto) -> Bool {
        guard let expected = photo.sha256, DuplicateRemover.isUnchanged(photo.record),
              let before = Snapshot(path: photo.id),
              (try? FileHasher.sha256(of: photo.record.url)) == expected,
              Snapshot(path: photo.id) == before
        else { return false }
        return true
    }
}
