import Darwin
import Foundation

/// Recorre carpetas y devuelve los archivos regulares candidatos.
struct FileScanner {
    let options: ScanOptions

    /// Rutas absolutas que nunca se recorren.
    static let systemPrefixes: [String] = {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return [
            "/System", "/Library", "/private", "/usr", "/bin", "/sbin", "/cores", "/dev",
            "/Applications", "\(home)/Library",
        ]
    }()

    /// Nombres de carpeta que se ignoran en cualquier disco.
    static let ignoredNames: Set<String> = [
        ".Trashes", ".Trash", ".Spotlight-V100", ".fseventsd", ".DocumentRevisions-V100",
        ".TemporaryItems", "$RECYCLE.BIN", "System Volume Information", ".git", "node_modules",
    ]

    struct Output {
        var files: [FileRecord] = []
        var skipped: [SkippedItem] = []
        var errors: [ScanError] = []
    }

    func scan(roots: [URL], progress: (Int, String) -> Void) throws -> Output {
        var out = Output()
        var visitedRoots: [String] = []
        let keys: [URLResourceKey] = [
            .isRegularFileKey, .isDirectoryKey, .isSymbolicLinkKey, .isPackageKey, .isHiddenKey,
            .creationDateKey, .contentModificationDateKey,
        ]

        // Quita raíces repetidas o contenidas en otra.
        let normalized = roots.map { $0.resolvingSymlinksInPath().standardizedFileURL }
        let sortedRoots = normalized.sorted { $0.path.count < $1.path.count }
        for root in sortedRoots {
            let rp = root.path
            if visitedRoots.contains(where: { rp == $0 || rp.hasPrefix($0.hasSuffix("/") ? $0 : $0 + "/") }) { continue }
            visitedRoots.append(rp)

            if let reason = Self.skipReason(for: root, isPackage: (try? root.resourceValues(forKeys: [.isPackageKey]))?.isPackage ?? false, isRoot: true) {
                out.skipped.append(SkippedItem(path: rp, reason: reason))
                continue
            }

            var enumOptions: FileManager.DirectoryEnumerationOptions = []
            if !options.includeHidden { enumOptions.insert(.skipsHiddenFiles) }

            let errorBox = ErrorBox()
            guard let enumerator = FileManager.default.enumerator(
                at: root, includingPropertiesForKeys: keys, options: enumOptions,
                errorHandler: { url, error in
                    errorBox.errors.append(ScanError(path: url.path, message: error.localizedDescription))
                    return true
                })
            else { continue }

            for case let url as URL in enumerator {
                try Task.checkCancellation()
                guard let values = try? url.resourceValues(forKeys: Set(keys)) else { continue }
                if values.isSymbolicLink == true { continue }

                if values.isDirectory == true {
                    if let reason = Self.skipReason(for: url, isPackage: values.isPackage ?? false, isRoot: false) {
                        enumerator.skipDescendants()
                        if reason != .package || url.pathExtension == "photoslibrary" {
                            out.skipped.append(SkippedItem(path: url.path, reason: reason))
                        }
                    }
                    continue
                }
                guard values.isRegularFile == true else { continue }

                var st = stat()
                guard lstat(url.path, &st) == 0 else {
                    out.errors.append(ScanError(path: url.path, message: String(cString: strerror(errno))))
                    continue
                }
                let size = Int64(st.st_size)
                guard size >= options.minimumSize else { continue }

                out.files.append(FileRecord(
                    url: url, size: size, device: Int64(st.st_dev), inode: UInt64(st.st_ino),
                    creationDate: values.creationDate, modificationDate: values.contentModificationDate,
                    privateSize: nil, linkCount: Int(st.st_nlink)))   // se calcula solo para duplicados
                if out.files.count % 500 == 0 { progress(out.files.count, url.path) }
            }
            out.errors.append(contentsOf: errorBox.errors)
        }
        progress(out.files.count, "")
        return out
    }

    /// ¿Alguna carpeta por encima es un paquete? Usa URL nuevas para no leer valores en caché.
    static func isInsidePackage(_ url: URL) -> Bool {
        var current = url.standardizedFileURL.deletingLastPathComponent()
        while current.path != "/" && !current.path.isEmpty {
            let fresh = URL(fileURLWithPath: current.path, isDirectory: true)
            if (try? fresh.resourceValues(forKeys: [.isPackageKey]))?.isPackage == true { return true }
            current = current.deletingLastPathComponent()
        }
        return false
    }

    static func skipReason(for url: URL, isPackage: Bool, isRoot: Bool) -> SkippedItem.Reason? {
        let path = url.path
        if url.pathExtension.lowercased() == "photoslibrary" { return .photosLibrary }
        // Una carpeta elegida dentro de una fototeca tampoco se toca.
        if isRoot, url.pathComponents.contains(where: { $0.lowercased().hasSuffix(".photoslibrary") }) {
            return .photosLibrary
        }
        // Una carpeta elegida a mano se respeta, salvo que sea un paquete o esté dentro de uno
        // (.app, bibliotecas de iMovie o Final Cut...): sus archivos internos no se tocan.
        // Las carpetas del sistema solo se saltan al recorrer.
        if isRoot { return isPackage || isInsidePackage(url) ? .package : nil }
        if systemPrefixes.contains(where: { path == $0 }) { return .systemFolder }
        if ignoredNames.contains(url.lastPathComponent) { return .systemFolder }
        if isPackage { return .package }
        return nil
    }

    /// Bytes privados del archivo en APFS (los que no comparte con clones). `nil` si no está disponible.
    static func privateSize(path: String) -> Int64? {
        var attrs = attrlist()
        attrs.bitmapcount = u_short(ATTR_BIT_MAP_COUNT)
        attrs.commonattr = attrgroup_t(ATTR_CMN_RETURNED_ATTRS)
        attrs.forkattr = attrgroup_t(ATTR_CMNEXT_PRIVATESIZE)
        // u_int32_t longitud + attribute_set_t (5 × u_int32_t) + off_t
        var buffer = [UInt8](repeating: 0, count: 64)
        let opts = UInt32(FSOPT_ATTR_CMN_EXTENDED | FSOPT_NOFOLLOW)
        let rc = buffer.withUnsafeMutableBytes { raw in
            getattrlist(path, &attrs, raw.baseAddress, raw.count, opts)
        }
        guard rc == 0 else { return nil }
        return buffer.withUnsafeBytes { raw -> Int64? in
            let returned = raw.loadUnaligned(fromByteOffset: 4, as: attribute_set_t.self)
            guard returned.forkattr & attrgroup_t(ATTR_CMNEXT_PRIVATESIZE) != 0 else { return nil }
            let offset = 4 + MemoryLayout<attribute_set_t>.size
            return raw.loadUnaligned(fromByteOffset: offset, as: Int64.self)
        }
    }
}

private final class ErrorBox: @unchecked Sendable {
    var errors: [ScanError] = []
}
