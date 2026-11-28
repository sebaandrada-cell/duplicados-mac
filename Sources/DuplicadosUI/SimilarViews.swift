import AppKit
import DuplicadosCore
import QuickLook
import SwiftUI

/// Pestaña «Fotos parecidas».
struct SimilarDetailView: View {
    @Bindable var model: SimilarModel
    let hasFolders: Bool

    var body: some View {
        switch model.state {
        case .idle:
            ContentUnavailableView {
                Label("Busca fotos parecidas", systemImage: "photo.stack")
            } description: {
                if hasFolders {
                    Text("""
                    Ráfagas, copias redimensionadas o recomprimidas, la misma foto en otro formato. \
                    Se analizan en este Mac con Vision. Pulsa Buscar fotos parecidas (⌘↩). \
                    No se marca nada para la Papelera hasta que tú lo elijas.
                    """)
                } else {
                    Text("""
                    Ráfagas, copias redimensionadas o recomprimidas, la misma foto en otro formato. \
                    Se analizan en este Mac con Vision. Añade carpetas a la izquierda. \
                    No se marca nada para la Papelera hasta que tú lo elijas.
                    """)
                }
            }
        case .scanning:
            VStack(spacing: 14) {
                if let p = model.progress, p.total > 0 {
                    ProgressView(value: Double(p.processed), total: Double(p.total)).frame(maxWidth: 420)
                    Text("\(p.phase.title): \(p.processed) de \(p.total)")
                } else {
                    ProgressView().controlSize(.large)
                    if let p = model.progress { Text("\(p.phase.title): \(p.processed)") } else { Text("Empezando…") }
                }
                Button("Cancelar") { model.cancel() }.keyboardShortcut(.cancelAction)
            }
            .monospacedDigit()
            .padding()
        case .finished:
            SimilarResultsView(model: model)
        }
    }
}

struct SimilarResultsView: View {
    @Bindable var model: SimilarModel
    @State private var preview: URL?
    @State private var confirming = false
    @State private var showUnreadable = false

    var body: some View {
        let groups = model.groups
        VStack(spacing: 0) {
            thresholdBar(groups: groups)
            Divider()
            if model.lastBatch != nil || model.restoredCount != nil || !model.trashFailures.isEmpty {
                SimilarBanner(model: model)
                Divider()
            }
            if groups.isEmpty {
                ContentUnavailableView("No hay fotos parecidas con este umbral", systemImage: "photo.on.rectangle",
                                       description: Text("Mueve el deslizador hacia «Más flexible» para ver parecidas más lejanas."))
            } else {
                List {
                    ForEach(groups) { group in
                        SimilarGroupSection(model: model, group: group, preview: $preview)
                    }
                }
                .listStyle(.inset(alternatesRowBackgrounds: false))
            }
            Divider()
            trashBar
        }
        .quickLookPreview($preview)
    }

    private func thresholdBar(groups: [SimilarGroup]) -> some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 1) {
                Text("\(groups.count)").font(.title3.weight(.semibold)).monospacedDigit()
                (groups.count == 1 ? Text("grupo") : Text("grupos")).font(.caption).foregroundStyle(.secondary)
            }
            .frame(minWidth: 50, alignment: .leading)
            Text("Casi idénticas").font(.caption).foregroundStyle(.secondary)
            Slider(value: $model.threshold, in: 0.02...SimilarDefaults.maximumDistance)
                .frame(maxWidth: 320)
                .help("Distancia de Vision: cuanto más a la derecha, más diferencias se aceptan.")
            Text("Más flexible").font(.caption).foregroundStyle(.secondary)
            Text(String(format: "%.2f", model.threshold)).monospacedDigit().foregroundStyle(.secondary)
            Button("Por defecto") { model.threshold = SimilarDefaults.threshold }
                .buttonStyle(.link)
                .disabled(abs(model.threshold - SimilarDefaults.threshold) < 0.001)
            Spacer()
            if let n = model.result?.unreadable.count, n > 0 {
                Button("\(n) sin leer") { showUnreadable = true }
                    .buttonStyle(.link)
                    .popover(isPresented: $showUnreadable, arrowEdge: .bottom) {
                        FailuresList(title: "Imágenes que no se pudieron leer o analizar", failures: model.result?.unreadable ?? [])
                    }
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
    }

    private var trashBar: some View {
        HStack(spacing: 12) {
            if model.isTrashing {
                ProgressView().controlSize(.small)
                Text("Comprobando y moviendo…").foregroundStyle(.secondary)
                Button("Cancelar") { model.cancelTrash() }
            } else if model.trashCount == 0 {
                Text("Marca las fotos que quieras mover. Ninguna viene marcada.").foregroundStyle(.secondary)
            } else {
                Text("Marcadas \(model.trashCount) · \(Format.bytes(model.trashBytes))").monospacedDigit()
            }
            Spacer()
            Button { confirming = true } label: { Label("Mover a la Papelera…", systemImage: "trash") }
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .disabled(model.trashCount == 0 || model.isTrashing)
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .confirmationDialog(model.trashCount == 1 ? Text("¿Mover 1 foto a la Papelera?") : Text("¿Mover \(model.trashCount) fotos a la Papelera?"),
                            isPresented: $confirming) {
            Button("Mover a la Papelera", role: .destructive) { model.startTrash() }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("""
            Son fotos parecidas, no idénticas: lo que tengan de distinto (encuadre, nitidez, metadatos) \
            se va con ellas. Antes de mover se comprueba que ninguna ha cambiado desde el análisis. \
            Podrás deshacerlo o restaurarlas desde el Historial.
            """) + (model.trashTouchesCloud
                ? Text("\n\nAtención: hay fotos en iCloud Drive u otra carpeta sincronizada. Al moverlas se quitan también de tus otros dispositivos.")
                : Text(verbatim: ""))
        }
    }
}

struct SimilarGroupSection: View {
    let model: SimilarModel
    let group: SimilarGroup
    @Binding var preview: URL?

    var body: some View {
        let keeper = model.keeper(in: group)
        Section {
            ForEach(group.photos) { photo in
                SimilarPhotoRow(photo: photo, isKeeper: photo == keeper,
                                marked: Binding(get: { model.isMarked(photo, in: group) },
                                                set: { model.setMarked($0, photo, in: group) }),
                                chooseKeeper: { model.setKeeper(photo, in: group) })
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) { preview = photo.record.url }
                    .contextMenu {
                        Button("Conservar esta") { model.setKeeper(photo, in: group) }
                        Button("Vista rápida") { preview = photo.record.url }
                        Button("Mostrar en el Finder") { NSWorkspace.shared.activateFileViewerSelecting([photo.record.url]) }
                    }
            }
        } header: {
            HStack {
                Text("\(group.photos.count) fotos parecidas")
                if model.isManual(group) { Text("elegida a mano").font(.caption).foregroundStyle(.secondary) }
                Spacer()
                Button("Marcar todas menos la que se queda") { model.markAllButKeeper(in: group) }
                    .buttonStyle(.link)
                    .font(.caption)
            }
        }
    }
}

struct SimilarPhotoRow: View {
    let photo: SimilarPhoto
    let isKeeper: Bool
    @Binding var marked: Bool
    let chooseKeeper: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: chooseKeeper) {
                Image(systemName: isKeeper ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isKeeper ? Color.green : Color.secondary)
            }
            .buttonStyle(.borderless)
            .help(isKeeper ? "Esta se queda" : "Conservar esta")
            .accessibilityLabel(isKeeper ? "Se queda: \(photo.record.url.lastPathComponent)" : "Conservar \(photo.record.url.lastPathComponent)")

            Thumbnail(url: photo.record.url, size: 72)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(photo.record.url.lastPathComponent).fontWeight(isKeeper ? .semibold : .regular)
                    if isKeeper { Badge(text: "SE QUEDA", color: .green) }
                }
                Group {
                    if let date = photo.info.captureDate {
                        Text("\(photo.info.pixelWidth) × \(photo.info.pixelHeight) · \(Format.bytes(photo.record.size)) · tomada \(Format.date(date))")
                    } else {
                        Text("\(photo.info.pixelWidth) × \(photo.info.pixelHeight) · \(Format.bytes(photo.record.size))")
                    }
                }
                    .font(.caption).foregroundStyle(.secondary).monospacedDigit()
                Text(Format.path(photo.record.url.deletingLastPathComponent().path))
                    .font(.caption).foregroundStyle(.secondary)
                    .lineLimit(1).truncationMode(.middle)
                    .help(photo.id)
            }
            Spacer(minLength: 12)
            Toggle("Papelera", isOn: $marked)
                .toggleStyle(.checkbox)
                .disabled(isKeeper)
                .help(isKeeper ? "La que se queda no se puede mover" : "Mover esta foto a la Papelera")
                .accessibilityLabel("Mover \(photo.record.url.lastPathComponent) a la Papelera")
        }
        .padding(.vertical, 3)
        .opacity(marked ? 0.6 : 1)
    }
}

struct SimilarBanner: View {
    let model: SimilarModel
    @State private var showFailures = false

    var body: some View {
        HStack(spacing: 10) {
            if let batch = model.lastBatch {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                (batch.entries.count == 1
                    ? Text("1 foto movida a la Papelera (\(Format.bytes(batch.freedBytes))). El espacio se libera al vaciarla.")
                    : Text("\(batch.entries.count) fotos movidas a la Papelera (\(Format.bytes(batch.freedBytes))). El espacio se libera al vaciarla."))
                    .lineLimit(2)
            } else if let n = model.restoredCount, n > 0 {
                Image(systemName: "arrow.uturn.backward.circle.fill").foregroundStyle(.blue)
                n == 1
                    ? Text("1 foto devuelta a su carpeta. Vuelve a buscar para verla en la lista.")
                    : Text("\(n) fotos devueltas a su carpeta. Vuelve a buscar para verlas en la lista.")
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
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
        .background(.green.opacity(model.lastBatch == nil ? 0 : 0.08))
    }
}
