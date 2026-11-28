import Foundation

/// Busca duplicados exactos en tres pasos: tamaño → hash del inicio → SHA-256 completo.
public struct DuplicateFinder: Sendable {
    public var options: ScanOptions
    /// Lecturas en paralelo. En discos mecánicos conviene 1 o 2.
    public var concurrency: Int

    public init(options: ScanOptions = ScanOptions(), concurrency: Int = 4) {
        self.options = options
        self.concurrency = max(1, concurrency)
    }

    @concurrent public func find(in roots: [URL],
                     progress: @Sendable (ScanProgress) -> Void = { _ in }) async throws -> ScanResult {
        // 1. Listar
        let scanned = try FileScanner(options: options).scan(roots: roots) { count, path in
            progress(ScanProgress(phase: .listing, processed: count, total: 0, currentPath: path))
        }
        var errors = scanned.errors

        // 2. Agrupar por tamaño y quedarnos con tamaños que tengan ≥ 2 archivos físicos distintos.
        let bySize = Dictionary(grouping: scanned.files, by: \.size)
            .filter { Set($0.value.map(PhysicalID.init)).count > 1 }

        // Un representante por archivo físico (los enlaces duros se leen una sola vez).
        func representatives(_ files: [FileRecord]) -> [FileRecord] {
            var seen = Set<PhysicalID>()
            return files.filter { seen.insert(PhysicalID($0)).inserted }
        }

        // 3. Hash parcial
        let partialCandidates = bySize.values.flatMap(representatives)
            .filter { $0.size > Int64(options.partialHashBytes) }
        let partialHashes = try await hashAll(partialCandidates, limit: options.partialHashBytes,
                                              phase: .partialHash, progress: progress, errors: &errors)

        var fullCandidates: [FileRecord] = []
        for (_, files) in bySize {
            let reps = representatives(files)
            if reps.first!.size <= Int64(options.partialHashBytes) {
                // Archivos pequeños: el hash parcial ya sería el completo.
                fullCandidates += reps
                continue
            }
            let byPartial = Dictionary(grouping: reps.filter { partialHashes[PhysicalID($0)] != nil },
                                       by: { partialHashes[PhysicalID($0)]! })
            fullCandidates += byPartial.values.filter { $0.count > 1 }.flatMap { $0 }
        }

        // 4. Hash completo
        let fullHashes = try await hashAll(fullCandidates, limit: nil,
                                           phase: .fullHash, progress: progress, errors: &errors)

        // 5. Montar grupos (incluyendo de nuevo los enlaces duros).
        var groupsByKey: [String: [FileRecord]] = [:]
        for (size, files) in bySize {
            for file in files {
                guard let h = fullHashes[PhysicalID(file)] else { continue }
                groupsByKey["\(size)-\(h)", default: []].append(file)
            }
        }
        let groups = groupsByKey.compactMap { key, files -> DuplicateGroup? in
            guard Set(files.map(PhysicalID.init)).count > 1 else { return nil }
            return DuplicateGroup(hash: String(key.split(separator: "-").last!),
                                  size: files[0].size,
                                  files: files.map { $0.withPrivateSize() }.sorted { $0.path < $1.path })
        }
        .sorted { ($0.size * Int64($0.physicalCount - 1)) > ($1.size * Int64($1.physicalCount - 1)) }

        progress(ScanProgress(phase: .done, processed: groups.count, total: groups.count, currentPath: nil))
        return ScanResult(groups: groups, filesScanned: scanned.files.count,
                          skipped: scanned.skipped, errors: errors)
    }

    private func hashAll(_ files: [FileRecord], limit: Int?, phase: ScanPhase,
                         progress: @Sendable (ScanProgress) -> Void,
                         errors: inout [ScanError]) async throws -> [PhysicalID: String] {
        var results: [PhysicalID: String] = [:]
        var done = 0
        let total = files.count
        try await withThrowingTaskGroup(of: (PhysicalID, Result<String, Error>, String).self) { group in
            var iterator = files.makeIterator()
            func addNext() -> Bool {
                guard let file = iterator.next() else { return false }
                group.addTask {
                    try Task.checkCancellation()
                    let r = Result { try FileHasher.sha256(of: file.url, limit: limit) }
                    return (PhysicalID(file), r, file.path)
                }
                return true
            }
            for _ in 0..<concurrency { if !addNext() { break } }
            while let (pid, result, path) = try await group.next() {
                switch result {
                case .success(let h): results[pid] = h
                case .failure(let e): errors.append(ScanError(path: path, message: e.localizedDescription))
                }
                done += 1
                if done % 50 == 0 || done == total {
                    progress(ScanProgress(phase: phase, processed: done, total: total, currentPath: path))
                }
                _ = addNext()
            }
        }
        return results
    }
}
