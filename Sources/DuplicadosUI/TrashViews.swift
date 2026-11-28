import AppKit
import DuplicadosCore
import SwiftUI

/// Barra inferior de resultados: cuánto se movería y el botón, con confirmación.
struct TrashBar: View {
    let model: ScanModel
    @State private var confirming = false

    var body: some View {
        HStack(spacing: 12) {
            if model.isTrashing {
                ProgressView().controlSize(.small)
                Text("Comprobando y moviendo…").foregroundStyle(.secondary)
                Button("Cancelar") { model.cancelTrash() }
                    .help("Para después del archivo actual. Lo ya movido se puede deshacer.")
            } else if model.trashCount == 0 {
                Text("Nada que mover").foregroundStyle(.secondary)
            } else {
                (model.trashCount == 1
                    ? Text("Se moverá 1 archivo · \(Format.bytes(model.trashBytes))")
                    : Text("Se moverán \(model.trashCount) archivos · \(Format.bytes(model.trashBytes))"))
                    .monospacedDigit()
            }
            Spacer()
            Button {
                confirming = true
            } label: {
                Label("Mover a la Papelera…", systemImage: "trash")
            }
            .buttonStyle(.borderedProminent)
            .tint(.red)
            .disabled(model.trashCount == 0 || model.isTrashing)
            .keyboardShortcut(.delete, modifiers: .command)
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .confirmationDialog(
            model.trashCount == 1 ? Text("¿Mover 1 archivo a la Papelera?") : Text("¿Mover \(model.trashCount) archivos a la Papelera?"),
            isPresented: $confirming
        ) {
            Button("Mover a la Papelera", role: .destructive) {
                model.startTrash()
            }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("""
            Se quedan los marcados con ✓ y los grupos con «No tocar». Antes de mover cada archivo se comprueba \
            que sigue siendo idéntico al que se queda. Podrás deshacerlo o restaurarlo desde el Historial. \
            Ocuparán espacio hasta que vacíes la Papelera (\(Format.bytes(model.trashBytes))).
            """) + (model.trashTouchesCloud
                ? Text("\n\nAtención: hay archivos en iCloud Drive u otra carpeta sincronizada. Al moverlos se quitan también de tus otros dispositivos.")
                : Text(verbatim: ""))
        }
    }
}

/// Aviso tras mover: cuánto se ha movido, Deshacer y los problemas, si los hubo.
struct TrashBanner: View {
    let model: ScanModel
    @State private var showFailures = false

    var body: some View {
        HStack(spacing: 10) {
            if let batch = model.lastBatch {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                (batch.entries.count == 1
                    ? Text("1 archivo movido a la Papelera (\(Format.bytes(batch.freedBytes))). El espacio se libera al vaciarla.")
                    : Text("\(batch.entries.count) archivos movidos a la Papelera (\(Format.bytes(batch.freedBytes))). El espacio se libera al vaciarla."))
                    .lineLimit(2)
            } else if let n = model.restoredCount, n > 0 {
                Image(systemName: "arrow.uturn.backward.circle.fill").foregroundStyle(.blue)
                n == 1
                    ? Text("1 archivo devuelto a su carpeta. Vuelve a buscar para verlo en la lista.")
                    : Text("\(n) archivos devueltos a su carpeta. Vuelve a buscar para verlos en la lista.")
            } else {
                Image(systemName: "info.circle").foregroundStyle(.secondary)
                Text("No se ha movido ni restaurado nada.")
            }
            Spacer()
            if !model.trashFailures.isEmpty {
                Button("\(model.trashFailures.count) sin mover") { showFailures = true }
                    .buttonStyle(.link)
                    .popover(isPresented: $showFailures, arrowEdge: .bottom) {
                        FailuresList(title: "No se han movido o restaurado", failures: model.trashFailures)
                    }
            }
            if model.lastBatch != nil {
                Button("Deshacer") { Task { await model.undoLast() } }
                    .disabled(model.isTrashing)
                    .keyboardShortcut("z", modifiers: .command)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
        .background(.green.opacity(model.lastBatch == nil ? 0 : 0.08))
    }
}

struct FailuresList: View {
    let title: LocalizedStringKey
    let failures: [ScanError]
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text(title).font(.headline)
                ForEach(failures.prefix(300), id: \.self) { f in
                    VStack(alignment: .leading) {
                        Text(Format.path(f.path)).font(.callout).textSelection(.enabled)
                        Text(f.message).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .padding()
        }
        .frame(width: 460, height: 300)
    }
}

/// Historial de lo movido a la Papelera, con Restaurar.
struct HistoryView: View {
    let model: ScanModel
    @Environment(\.dismiss) private var dismiss
    @State private var expanded: UUID?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Historial de la Papelera").font(.title3.weight(.semibold))
                Spacer()
                Button("Mostrar registro en el Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting([TrashLog.standard.fileURL])
                }
                .buttonStyle(.link)
            }
            .padding()
            Divider()
            if model.history.isEmpty {
                ContentUnavailableView("Todavía no se ha movido nada", systemImage: "trash.slash")
            } else {
                List {
                    ForEach(model.history) { batch in
                        DisclosureGroup(isExpanded: Binding(
                            get: { expanded == batch.id },
                            set: { expanded = $0 ? batch.id : nil })
                        ) {
                            ForEach(batch.entries, id: \.self) { e in
                                HStack {
                                    Image(systemName: e.restored ? "arrow.uturn.backward.circle" : "trash")
                                        .foregroundStyle(e.restored ? Color.green : Color.secondary)
                                    Text(Format.path(e.originalPath)).lineLimit(1).truncationMode(.middle)
                                        .help(e.originalPath)
                                    Spacer()
                                    Text(Format.bytes(e.size)).monospacedDigit().foregroundStyle(.secondary)
                                }
                                .font(.callout)
                            }
                        } label: {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(batch.date.formatted(date: .abbreviated, time: .shortened))
                                    let freed = Format.bytes(batch.entries.reduce(0) { $0 + $1.freed })
                                    (batch.entries.count == 1 ? Text("1 archivo · \(freed)") : Text("\(batch.entries.count) archivos · \(freed)"))
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if batch.isFullyRestored {
                                    Text("Restaurado").font(.caption).foregroundStyle(.green)
                                } else {
                                    Button("Restaurar") { Task { await model.restore(batch.id) } }
                                        .disabled(model.isTrashing)
                                }
                            }
                        }
                    }
                }
            }
            if !model.trashFailures.isEmpty {
                Divider()
                Text("\(model.trashFailures.count) sin restaurar: \(model.trashFailures.first!.message)")
                    .font(.caption).foregroundStyle(.orange).padding(.horizontal).padding(.top, 6)
            }
            HStack {
                Text("Restaurar devuelve cada archivo a su carpeta si sigue en la Papelera y no hay otro con el mismo nombre.")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Cerrar") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            .padding()
        }
        .frame(width: 640, height: 460)
    }
}
