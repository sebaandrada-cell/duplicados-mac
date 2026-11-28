import Foundation

/// Regla para decidir qué archivo de cada grupo se queda.
public enum KeeperPolicy: Sendable, Equatable {
    /// El de fecha de creación (o modificación) más antigua.
    case oldest
    /// El de ruta más corta (suele ser el «original» y no la copia anidada).
    case shortestPath
    /// El primero que esté dentro de alguna de estas carpetas; si ninguno, el más antiguo.
    case preferFolders([URL])

    public func keeper(in group: DuplicateGroup) -> FileRecord {
        let files = group.files
        switch self {
        case .oldest:
            return files.min(by: Self.olderFirst)!
        case .shortestPath:
            return files.min { ($0.path.count, $0.path) < ($1.path.count, $1.path) }!
        case .preferFolders(let folders):
            let prefixes = folders.map { Self.normalized($0.path) }
                .map { $0.hasSuffix("/") ? $0 : $0 + "/" }
            for prefix in prefixes {
                if let match = files.filter({ Self.normalized($0.path).hasPrefix(prefix) }).min(by: Self.olderFirst) {
                    return match
                }
            }
            return files.min(by: Self.olderFirst)!
        }
    }

    /// Misma forma para rutas con y sin «/private» (/private/var ≡ /var, /private/tmp ≡ /tmp).
    static func normalized(_ path: String) -> String {
        let p = (path as NSString).standardizingPath
        for alias in ["/private/var/", "/private/tmp/", "/private/etc/"] where p.hasPrefix(alias) {
            return String(p.dropFirst("/private".count))
        }
        return p
    }

    static func olderFirst(_ a: FileRecord, _ b: FileRecord) -> Bool {
        let da = a.creationDate ?? a.modificationDate ?? .distantFuture
        let db = b.creationDate ?? b.modificationDate ?? .distantFuture
        if da != db { return da < db }
        return a.path < b.path
    }
}
