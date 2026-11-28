import DuplicadosCore
import Foundation

// Fase 1: solo lectura. Busca y muestra duplicados; no mueve ni borra nada.

let usage = """
Uso: duplicados CARPETA [CARPETA...] [--min TAMAÑO] [--ocultos] [--hilos N] [--quedar antiguo|corta]

  --min TAMAÑO   Ignora archivos menores (ej. 100K, 5M, 1G). Por defecto, 1 byte.
  --ocultos      Incluye archivos y carpetas ocultos.
  --hilos N      Lecturas en paralelo (1–2 en discos mecánicos). Por defecto, 4.
  --quedar       Qué archivo se queda en cada grupo: el más antiguo (por defecto) o el de ruta más corta.

No mueve ni borra nada: solo informa.
"""

func parseSize(_ s: String) -> Int64? {
    let units: [Character: Int64] = ["K": 1 << 10, "M": 1 << 20, "G": 1 << 30]
    let upper = s.uppercased()
    if let last = upper.last, let mult = units[last], let n = Double(upper.dropLast()) {
        return Int64(n * Double(mult))
    }
    return Int64(upper)
}

func formatBytes(_ b: Int64) -> String {
    let f = ByteCountFormatter()
    f.countStyle = .file
    f.allowsNonnumericFormatting = false
    return f.string(fromByteCount: b)
}

var args = Array(CommandLine.arguments.dropFirst())
var roots: [URL] = []
var options = ScanOptions()
var threads = 4
var policy = KeeperPolicy.oldest

while !args.isEmpty {
    let a = args.removeFirst()
    switch a {
    case "-h", "--help", "--ayuda": print(usage); exit(0)
    case "--min":
        guard let v = args.first, let n = parseSize(v) else { print(usage); exit(2) }
        args.removeFirst(); options.minimumSize = max(1, n)
    case "--ocultos": options.includeHidden = true
    case "--hilos":
        guard let v = args.first, let n = Int(v) else { print(usage); exit(2) }
        args.removeFirst(); threads = n
    case "--quedar":
        guard let v = args.first else { print(usage); exit(2) }
        args.removeFirst()
        policy = v == "corta" ? .shortestPath : .oldest
    default:
        let url = URL(fileURLWithPath: (a as NSString).expandingTildeInPath)
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue else {
            FileHandle.standardError.write(Data("No es una carpeta: \(a)\n".utf8)); exit(2)
        }
        roots.append(url)
    }
}
guard !roots.isEmpty else { print(usage); exit(2) }

let isTTY = isatty(STDERR_FILENO) == 1
let start = Date()
let result = try await DuplicateFinder(options: options, concurrency: threads).find(in: roots) { p in
    guard isTTY else { return }
    let count = p.total > 0 ? "\(p.processed)/\(p.total)" : "\(p.processed)"
    FileHandle.standardError.write(Data("\r\u{1B}[K\(p.phase.rawValue): \(count)".utf8))
}
if isTTY { FileHandle.standardError.write(Data("\r\u{1B}[K".utf8)) }

var totalReclaim: Int64 = 0
for (i, group) in result.groups.enumerated() {
    let keeper = policy.keeper(in: group)
    let reclaim = group.reclaimableBytes(keeping: keeper)
    totalReclaim += reclaim
    print("\nGrupo \(i + 1) · \(group.files.count) archivos de \(formatBytes(group.size)) · recuperable: \(formatBytes(reclaim))")
    for f in group.files {
        let mark = f == keeper ? "QUEDA " : "  -   "
        var notes: [String] = []
        if f.linkCount > 1 { notes.append("enlace duro") }
        if let p = f.privateSize, p < f.size / 2 { notes.append("clon APFS") }
        print("  \(mark)\(f.path)\(notes.isEmpty ? "" : "  [\(notes.joined(separator: ", "))]")")
    }
}

let secs = String(format: "%.1f", Date().timeIntervalSince(start))
print("""

Resumen
  Archivos revisados: \(result.filesScanned)
  Grupos de duplicados: \(result.groups.count)
  Espacio recuperable: \(formatBytes(totalReclaim))
  Tiempo: \(secs) s
""")
let photoLibs = result.skipped.filter { $0.reason == .photosLibrary }
if !photoLibs.isEmpty {
    print("  Fototecas excluidas (usa el álbum Duplicados de la app Fotos):")
    photoLibs.forEach { print("    \($0.path)") }
}
if !result.errors.isEmpty {
    print("  No se pudieron leer \(result.errors.count) elementos. Primeros:")
    result.errors.prefix(5).forEach { print("    \($0.path): \($0.message)") }
}
