import DuplicadosCore
import Foundation
import Observation

/// Regla elegida en la interfaz para decidir qué archivo se queda.
public enum KeeperRule: String, CaseIterable, Identifiable, Sendable {
    case oldest, shortestPath, preferredFolder
    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .oldest: String(localized: "El más antiguo")
        case .shortestPath: String(localized: "El de ruta más corta")
        case .preferredFolder: String(localized: "El de una carpeta concreta")
        }
    }
}

/// Estado de la ventana: carpetas elegidas, escaneo en curso, resultado y qué archivo se queda.
@MainActor @Observable
public final class ScanModel {
    public enum State: Equatable { case idle, scanning, finished }

    public private(set) var folders: [URL] = []
    public private(set) var state: State = .idle
    public private(set) var result: ScanResult?
    public private(set) var progress: ScanProgress?
    public private(set) var elapsed: TimeInterval = 0

    public var rule: KeeperRule = .oldest
    public var preferredFolder: URL?
    public var minimumSize: Int64 = 1
    public var includeHidden = false
    /// Disco mecánico o de red: una sola lectura a la vez.
    public var slowDisk = false

    /// Elección manual: hash del grupo → ruta del archivo que se queda.
    private var manualKeepers: [String: String] = [:]
    private var task: Task<Void, Never>?
    private var trashTask: Task<Void, Never>?

    /// Grupos que el usuario ha decidido no tocar (por hash).
    private var excludedGroups: Set<String> = []
    private let remover: DuplicateRemover

    /// Lo último movido a la Papelera desde esta ventana (para Deshacer).
    public private(set) var lastBatch: TrashBatch?
    /// Historial completo guardado en disco, lo más reciente primero.
    public private(set) var history: [TrashBatch] = []
    /// Moviendo o restaurando en este momento.
    public private(set) var isTrashing = false
    /// Problemas de la última operación de Papelera o restauración.
    public private(set) var trashFailures: [ScanError] = []
    /// Archivos devueltos en la última restauración (para el aviso); `nil` si no hubo.
    public private(set) var restoredCount: Int? = nil

    public init(remover: DuplicateRemover = DuplicateRemover()) {
        self.remover = remover
        history = remover.log.load().reversed()
    }

    // MARK: Carpetas

    public func add(_ urls: [URL]) {
        guard !isTrashing else { return }
        for url in urls {
            let normalized = url.standardizedFileURL.resolvingSymlinksInPath()
            guard !folders.contains(where: { $0.path == normalized.path }) else { continue }
            folders.append(normalized)
        }
        discardResult()
    }

    public func remove(_ url: URL) {
        guard !isTrashing else { return }
        folders.removeAll { $0.path == url.path }
        discardResult()
    }

    // MARK: Escaneo

    public func start() {
        guard !folders.isEmpty, state != .scanning, !isTrashing else { return }
        discardResult()
        state = .scanning
        let finder = DuplicateFinder(
            options: ScanOptions(minimumSize: max(1, minimumSize), includeHidden: includeHidden),
            concurrency: slowDisk ? 1 : 4)
        let roots = folders
        let started = Date()

        // El motor avisa desde otros hilos; solo se pinta el último aviso pendiente.
        let (updates, sink) = AsyncStream.makeStream(of: ScanProgress.self, bufferingPolicy: .bufferingNewest(1))
        Task { [weak self] in
            for await p in updates {
                guard let self, self.state == .scanning else { continue }
                self.progress = p
            }
        }

        task = Task { [weak self] in
            defer { sink.finish() }
            do {
                let result = try await finder.find(in: roots) { sink.yield($0) }
                guard let self, !Task.isCancelled else { return }
                self.result = result
                self.elapsed = Date().timeIntervalSince(started)
                self.state = .finished
            } catch {
                // Cancelado: cancel() ya dejó el estado en reposo.
            }
        }
    }

    public func cancel() {
        guard !isTrashing else { return }
        task?.cancel()
        discardResult()
    }

    /// Espera a que termine el escaneo en curso.
    public func waitForScan() async {
        await task?.value
    }

    private func discardResult() {
        if state == .scanning { task?.cancel() }
        result = nil
        progress = nil
        manualKeepers = [:]
        excludedGroups = []
        state = .idle
    }

    // MARK: Qué archivo se queda

    public func keeper(in group: DuplicateGroup) -> FileRecord {
        if let path = manualKeepers[group.hash], let file = group.files.first(where: { $0.path == path }) {
            return file
        }
        return policy.keeper(in: group)
    }

    public func isManual(_ group: DuplicateGroup) -> Bool {
        manualKeepers[group.hash] != nil
    }

    public func setKeeper(_ file: FileRecord, in group: DuplicateGroup) {
        manualKeepers[group.hash] = file.path
    }

    public func resetKeepers() {
        manualKeepers = [:]
    }

    public func reclaimable(in group: DuplicateGroup) -> Int64 {
        group.reclaimableBytes(keeping: keeper(in: group))
    }

    public var totalReclaimable: Int64 {
        result?.groups.reduce(0) { $0 + reclaimable(in: $1) } ?? 0
    }

    private var policy: KeeperPolicy {
        switch rule {
        case .oldest: .oldest
        case .shortestPath: .shortestPath
        case .preferredFolder: preferredFolder.map { .preferFolders([$0]) } ?? .oldest
        }
    }

    // MARK: Papelera

    public func isExcluded(_ group: DuplicateGroup) -> Bool { excludedGroups.contains(group.hash) }

    public func setExcluded(_ excluded: Bool, _ group: DuplicateGroup) {
        if excluded { excludedGroups.insert(group.hash) } else { excludedGroups.remove(group.hash) }
    }

    /// Grupos que se van a tocar, con el archivo que se queda en cada uno.
    private var plan: [(group: DuplicateGroup, keeper: FileRecord)] {
        (result?.groups ?? []).filter { !isExcluded($0) }.map { ($0, keeper(in: $0)) }
    }

    /// Archivos que irían a la Papelera (los enlaces duros del que se queda no cuentan).
    public var trashCount: Int {
        plan.reduce(0) { total, item in
            let keeperInode = (item.keeper.device, item.keeper.inode)
            return total + item.group.files.filter { $0 != item.keeper && ($0.device, $0.inode) != keeperInode }.count
        }
    }

    public var trashBytes: Int64 {
        plan.reduce(0) { $0 + $1.group.reclaimableBytes(keeping: $1.keeper) }
    }

    /// Empieza a mover a la Papelera lo que hay en el plan. Mientras dura, no se puede buscar,
    /// cambiar de carpeta ni restaurar; se puede cancelar con `cancelTrash()` entre archivos.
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
            self.history = remover.log.load().reversed()
            self.isTrashing = false
        }
    }

    /// Para después del archivo que se esté moviendo. Lo ya movido queda registrado y se puede deshacer.
    public func cancelTrash() {
        trashTask?.cancel()
    }

    public func waitForTrash() async {
        await trashTask?.value
    }

    public func moveToTrash() async {
        startTrash()
        await waitForTrash()
    }

    /// Carpetas sincronizadas: mover un archivo a la Papelera aquí lo quita de todos los dispositivos.
    nonisolated static func isCloudSynced(_ path: String) -> Bool {
        path.contains("/Library/Mobile Documents/") || path.contains("/Library/CloudStorage/")
    }

    /// Algún archivo del plan está en iCloud Drive, Dropbox, OneDrive o Google Drive.
    public var trashTouchesCloud: Bool {
        plan.contains { item in
            item.group.files.contains { $0 != item.keeper && Self.isCloudSynced($0.path) }
        }
    }

    public func undoLast() async {
        guard let batch = lastBatch else { return }
        await restore(batch.id)
        if history.first(where: { $0.id == batch.id })?.isFullyRestored == true { lastBatch = nil }
    }

    /// Restaura un lote del historial. Los archivos vuelven a su sitio; para verlos en la lista hay que volver a buscar.
    public func restore(_ batchID: UUID) async {
        guard !isTrashing else { return }
        isTrashing = true
        defer { isTrashing = false }
        let before = history.first { $0.id == batchID }?.entries.filter(\.restored).count ?? 0
        trashFailures = await remover.restore(batchID)
        history = remover.log.load().reversed()
        let after = history.first { $0.id == batchID }?.entries.filter(\.restored).count ?? 0
        restoredCount = after - before
        if lastBatch?.id == batchID, history.first(where: { $0.id == batchID })?.isFullyRestored == true {
            lastBatch = nil
        }
    }

    public func reloadHistory() {
        history = remover.log.load().reversed()
    }
}
