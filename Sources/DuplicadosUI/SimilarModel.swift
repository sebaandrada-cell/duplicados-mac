import DuplicadosCore
import Foundation
import Observation

/// Estado de la pestaña «Parecidas»: búsqueda, umbral, qué foto se queda y cuáles se marcan para la Papelera.
/// Ninguna foto viene marcada: marcar es la revisión explícita del usuario.
@MainActor @Observable
public final class SimilarModel {
    public enum State: Equatable { case idle, scanning, finished }

    public private(set) var state: State = .idle
    public private(set) var result: SimilarScanResult?
    public private(set) var progress: SimilarProgress?
    /// Deslizador: distancia máxima para considerar dos fotos parecidas.
    public var threshold: Double = SimilarDefaults.threshold
    public var keeperRule: SimilarKeeperRule = .highestResolution
    public var includeHidden = false
    public var slowDisk = false

    public private(set) var isTrashing = false
    public private(set) var lastBatch: TrashBatch?
    public private(set) var trashFailures: [ScanError] = []
    public private(set) var restoredCount: Int?

    /// Por id de grupo (que cambia si cambian sus miembros): así, al mover el umbral, un grupo distinto
    /// empieza sin marcas y con la regla por defecto.
    private var manualKeepers: [String: String] = [:]
    private var marks: [String: Set<String>] = [:]

    private let finder: @Sendable ([URL], Bool, Int, @escaping @Sendable (SimilarProgress) -> Void) async throws -> SimilarScanResult
    private let remover: SimilarRemover
    private var task: Task<Void, Never>?
    private var trashTask: Task<Void, Never>?

    public init<A: PhotoAnalyzing>(analyzer: A, remover: SimilarRemover = SimilarRemover()) {
        self.remover = remover
        finder = { roots, hidden, concurrency, progress in
            try await SimilarPhotoFinder(
                analyzer: analyzer,
                options: SimilarOptions(maximumDistance: SimilarDefaults.maximumDistance, includeHidden: hidden),
                concurrency: concurrency
            ).find(in: roots, progress: progress)
        }
    }

    public convenience init() {
        self.init(analyzer: VisionAnalyzer())
    }

    // MARK: Búsqueda

    public func start(folders: [URL]) {
        guard !folders.isEmpty, state != .scanning, !isTrashing else { return }
        reset()
        state = .scanning
        let (updates, sink) = AsyncStream.makeStream(of: SimilarProgress.self, bufferingPolicy: .bufferingNewest(1))
        Task { [weak self] in
            for await p in updates {
                guard let self, self.state == .scanning else { continue }
                self.progress = p
            }
        }
        let finder = self.finder
        let hidden = includeHidden
        let concurrency = slowDisk ? 1 : 3
        task = Task { [weak self] in
            defer { sink.finish() }
            do {
                let result = try await finder(folders, hidden, concurrency) { sink.yield($0) }
                guard let self, !Task.isCancelled else { return }
                self.result = result
                self.state = .finished
            } catch {
                // Cancelado o fallo de lectura de las carpetas: vuelve al inicio.
                if let self, self.state == .scanning { self.state = .idle }
            }
        }
    }

    public func cancel() {
        guard !isTrashing else { return }
        task?.cancel()
        reset()
    }

    public func waitForScan() async { await task?.value }

    /// Olvida el resultado (al cambiar de carpetas).
    public func reset() {
        guard !isTrashing else { return }
        if state == .scanning { task?.cancel() }
        result = nil
        progress = nil
        manualKeepers = [:]
        marks = [:]
        state = .idle
    }

    // MARK: Grupos, la que se queda y las marcadas

    public var groups: [SimilarGroup] { result?.groups(threshold: threshold) ?? [] }

    public func keeper(in group: SimilarGroup) -> SimilarPhoto {
        if let path = manualKeepers[group.id], let photo = group.photos.first(where: { $0.id == path }) { return photo }
        return keeperRule.keeper(in: group)
    }

    public func isManual(_ group: SimilarGroup) -> Bool { manualKeepers[group.id] != nil }

    public func setKeeper(_ photo: SimilarPhoto, in group: SimilarGroup) {
        manualKeepers[group.id] = photo.id
        marks[group.id]?.remove(photo.id)   // la que se queda nunca va a la Papelera
    }

    public func isMarked(_ photo: SimilarPhoto, in group: SimilarGroup) -> Bool {
        marks[group.id]?.contains(photo.id) == true && photo != keeper(in: group)
    }

    public func setMarked(_ marked: Bool, _ photo: SimilarPhoto, in group: SimilarGroup) {
        guard photo != keeper(in: group) else { return }
        if marked { marks[group.id, default: []].insert(photo.id) } else { marks[group.id]?.remove(photo.id) }
    }

    /// Marca todas menos la que se queda (atajo por grupo).
    public func markAllButKeeper(in group: SimilarGroup) {
        let keep = keeper(in: group)
        marks[group.id] = Set(group.photos.filter { $0 != keep }.map(\.id))
    }

    private var plan: [SimilarPlanItem] {
        groups.compactMap { g in
            let keep = keeper(in: g)
            let chosen = g.photos.filter { isMarked($0, in: g) }
            return chosen.isEmpty ? nil : SimilarPlanItem(group: g, keeper: keep, toTrash: chosen)
        }
    }

    public var trashCount: Int { plan.reduce(0) { $0 + $1.toTrash.count } }
    public var trashBytes: Int64 { plan.reduce(0) { $0 + $1.toTrash.reduce(0) { $0 + $1.record.size } } }
    public var trashTouchesCloud: Bool {
        plan.contains { $0.toTrash.contains { ScanModel.isCloudSynced($0.id) } }
    }

    // MARK: Papelera

    public func startTrash() {
        guard !isTrashing, state == .finished, trashCount > 0 else { return }
        isTrashing = true
        let plan = self.plan
        let remover = self.remover
        trashTask = Task { [weak self] in
            let outcome = await remover.moveToTrash(plan)
            guard let self else { return }
            self.trashFailures = outcome.failures
            self.restoredCount = nil
            if let batch = outcome.batch {
                self.lastBatch = batch
                self.result = self.result?.removing(paths: Set(batch.entries.map(\.originalPath)))
            }
            self.isTrashing = false
        }
    }

    public func cancelTrash() { trashTask?.cancel() }
    public func waitForTrash() async { await trashTask?.value }

    public func moveToTrash() async {
        startTrash()
        await waitForTrash()
    }

    public func undoLast() async {
        guard let batch = lastBatch, !isTrashing else { return }
        isTrashing = true
        defer { isTrashing = false }
        let restorer = DuplicateRemover(trasher: remover.trasher, log: remover.log)
        trashFailures = await restorer.restore(batch.id)
        let after = remover.log.load().first { $0.id == batch.id }
        restoredCount = after.map { $0.entries.filter(\.restored).count } ?? 0
        if after?.isFullyRestored == true { lastBatch = nil }
    }
}
