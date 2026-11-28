import AppKit
import DuplicadosCore
import QuickLook
import SwiftUI
import UniformTypeIdentifiers

public struct ContentView: View {
    @State private var model = ScanModel()
    @State private var similar = SimilarModel()
    @State private var mode: SearchMode = .exact
    @State private var showHistory = false
    private let initialFolders: [URL]

    /// `initialFolders`: carpetas pasadas al abrir la app (por ejemplo, `open Duplicados.app --args ~/Fotos`).
    public init(initialFolders: [URL] = []) {
        self.initialFolders = initialFolders
    }

    public var body: some View {
        NavigationSplitView {
            SidebarView(model: model, similar: similar, mode: mode)
                .navigationSplitViewColumnWidth(min: 260, ideal: 300, max: 400)
        } detail: {
            switch mode {
            case .exact:
                switch model.state {
                case .idle: IdleView(model: model)
                case .scanning: ScanningView(model: model)
                case .finished: ResultsView(model: model)
                }
            case .similar:
                SimilarDetailView(model: similar, hasFolders: !model.folders.isEmpty)
            }
        }
        .frame(minWidth: 900, minHeight: 560)
        .onAppear { if model.folders.isEmpty, !initialFolders.isEmpty { model.add(initialFolders) } }
        .onChange(of: model.folders) { similar.reset() }
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("Buscar", selection: $mode) {
                    ForEach(SearchMode.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .help("Idénticos: mismo contenido byte a byte. Parecidas: fotos que se ven casi iguales.")
            }
            ToolbarItem(placement: .primaryAction) {
                Button("Historial", systemImage: "clock.arrow.circlepath") {
                    model.reloadHistory()
                    showHistory = true
                }
                .help("Lo que se ha movido a la Papelera y cómo restaurarlo")
            }
        }
        .sheet(isPresented: $showHistory) { HistoryView(model: model) }
    }
}

enum SearchMode: String, CaseIterable, Identifiable {
    case exact, similar
    var id: String { rawValue }
    var title: String { self == .exact ? String(localized: "Idénticos") : String(localized: "Fotos parecidas") }
}

// MARK: - Barra lateral

struct SidebarView: View {
    @Bindable var model: ScanModel
    @Bindable var similar: SimilarModel
    let mode: SearchMode
    @State private var dropTargeted = false

    /// Algo en marcha en cualquiera de las dos búsquedas: no se cambian carpetas ni opciones.
    private var busy: Bool {
        model.state == .scanning || model.isTrashing || similar.state == .scanning || similar.isTrashing
    }

    private let sizeOptions: [(LocalizedStringKey, Int64)] = [
        ("Todos", 1), ("100 KB", 100 << 10), ("1 MB", 1 << 20), ("10 MB", 10 << 20), ("100 MB", 100 << 20),
    ]

    var body: some View {
        Form {
            Section("Carpetas") {
                if model.folders.isEmpty {
                    Text("Añade carpetas o discos, o arrástralos aquí.")
                        .foregroundStyle(.secondary)
                }
                ForEach(model.folders, id: \.self) { url in
                    HStack {
                        Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                            .resizable().frame(width: 18, height: 18)
                        Text(url.lastPathComponent.isEmpty ? url.path : url.lastPathComponent)
                            .lineLimit(1).truncationMode(.middle)
                            .help(url.path)
                        Spacer()
                        Button { model.remove(url) } label: { Image(systemName: "minus.circle.fill") }
                            .buttonStyle(.borderless).foregroundStyle(.secondary)
                            .help("Quitar")
                            .accessibilityLabel("Quitar \(url.lastPathComponent)")
                            .disabled(busy)
                    }
                }
                Button("Añadir carpeta…", systemImage: "plus") { chooseFolders() }
                    .disabled(busy)
            }

            Section("Opciones") {
                Picker("Tamaño mínimo", selection: $model.minimumSize) {
                    ForEach(sizeOptions, id: \.1) { Text($0.0).tag($0.1) }
                }
                Toggle("Incluir archivos ocultos", isOn: $model.includeHidden)
                Toggle("Disco lento (mecánico o de red)", isOn: $model.slowDisk)
                    .help("Lee un archivo cada vez. Más lento en SSD, más rápido en discos de platos.")
            }
            .disabled(busy)

            if mode == .similar {
                Section("Qué foto se queda") {
                    Picker("Regla", selection: $similar.keeperRule) {
                        Text("La de mayor resolución").tag(SimilarKeeperRule.highestResolution)
                        Text("La más antigua").tag(SimilarKeeperRule.oldest)
                    }
                    .labelsHidden()
                    .pickerStyle(.radioGroup)
                }
            } else {
            Section("Qué archivo se queda") {
                Picker("Regla", selection: $model.rule) {
                    ForEach(KeeperRule.allCases) { Text($0.title).tag($0) }
                }
                .labelsHidden()
                .pickerStyle(.radioGroup)
                if model.rule == .preferredFolder {
                    HStack {
                        Text(model.preferredFolder.map { Format.path($0.path) } ?? String(localized: "Ninguna elegida"))
                            .lineLimit(1).truncationMode(.middle)
                            .foregroundStyle(model.preferredFolder == nil ? .secondary : .primary)
                        Spacer()
                        Button("Elegir…") { choosePreferred() }
                    }
                }
            }
            }

            Section {
                if mode == .exact && model.state == .scanning {
                    Button("Cancelar", role: .cancel) { model.cancel() }
                        .frame(maxWidth: .infinity)
                } else if mode == .similar && similar.state == .scanning {
                    Button("Cancelar", role: .cancel) { similar.cancel() }
                        .frame(maxWidth: .infinity)
                } else {
                    Button {
                        if mode == .exact {
                            model.start()
                        } else {
                            similar.includeHidden = model.includeHidden
                            similar.slowDisk = model.slowDisk
                            similar.start(folders: model.folders)
                        }
                    } label: {
                        Label(mode == .exact ? "Buscar duplicados" : "Buscar fotos parecidas",
                              systemImage: mode == .exact ? "magnifyingglass" : "photo.stack")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(model.folders.isEmpty || busy)
                }
            }
        }
        .formStyle(.grouped)
        .overlay {
            if dropTargeted {
                RoundedRectangle(cornerRadius: 8).stroke(Color.accentColor, lineWidth: 3).padding(4)
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            let folders = urls.filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
            guard !folders.isEmpty, !busy else { return false }
            model.add(folders)
            return true
        } isTargeted: { dropTargeted = $0 }
    }

    private func chooseFolders() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = true
        panel.prompt = String(localized: "Añadir")
        panel.message = String(localized: "Elige las carpetas o discos donde buscar duplicados.")
        if panel.runModal() == .OK { model.add(panel.urls) }
    }

    private func choosePreferred() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.prompt = String(localized: "Elegir")
        panel.message = String(localized: "Si un duplicado está en esta carpeta, se queda ese.")
        panel.directoryURL = model.folders.first
        if panel.runModal() == .OK { model.preferredFolder = panel.url }
    }
}

// MARK: - Estados

struct IdleView: View {
    let model: ScanModel
    var body: some View {
        ContentUnavailableView {
            Label("Busca archivos repetidos", systemImage: "doc.on.doc")
        } description: {
            Text(model.folders.isEmpty
                 ? "Añade una o varias carpetas a la izquierda y pulsa Buscar. No se mueve ni se borra nada."
                 : "Pulsa Buscar duplicados (⌘↩). No se mueve ni se borra nada.")
        }
    }
}

struct ScanningView: View {
    let model: ScanModel
    var body: some View {
        VStack(spacing: 14) {
            let p = model.progress
            if let p, p.total > 0 {
                ProgressView(value: Double(p.processed), total: Double(p.total))
                    .frame(maxWidth: 420)
                Text("\(p.phase.title): \(p.processed) de \(p.total)")
            } else {
                ProgressView().controlSize(.large)
                if let p { Text("\(p.phase.title): \(p.processed) archivos") } else { Text("Empezando…") }
            }
            Text(p?.currentPath.map(Format.path) ?? " ")
                .font(.caption).foregroundStyle(.secondary)
                .lineLimit(1).truncationMode(.middle).frame(maxWidth: 520)
            Button("Cancelar") { model.cancel() }.keyboardShortcut(.cancelAction)
        }
        .padding()
        .monospacedDigit()
    }
}

// MARK: - Resultados

struct ResultsView: View {
    @Bindable var model: ScanModel
    @State private var filter = ""
    @State private var preview: URL?

    private var groups: [DuplicateGroup] {
        let all = model.result?.groups ?? []
        let q = filter.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return all }
        return all.filter { $0.files.contains { $0.path.localizedCaseInsensitiveContains(q) } }
    }

    var body: some View {
        VStack(spacing: 0) {
            SummaryBar(model: model)
            Divider()
            if model.lastBatch != nil || !model.trashFailures.isEmpty || model.restoredCount != nil {
                TrashBanner(model: model)
                Divider()
            }
            if groups.isEmpty {
                ContentUnavailableView(
                    filter.isEmpty ? "No hay duplicados" : "Nada coincide con «\(filter)»",
                    systemImage: filter.isEmpty ? "checkmark.circle" : "magnifyingglass")
            } else {
                List {
                    ForEach(groups) { group in
                        GroupSection(model: model, group: group, preview: $preview)
                    }
                }
                .listStyle(.inset(alternatesRowBackgrounds: false))
            }
            Divider()
            TrashBar(model: model)
        }
        .searchable(text: $filter, prompt: "Filtrar por nombre o ruta")
        .quickLookPreview($preview)
        .toolbar {
            ToolbarItem {
                Button("Restablecer elección", systemImage: "arrow.uturn.backward") { model.resetKeepers() }
                    .help("Vuelve a aplicar la regla en todos los grupos")
            }
        }
    }
}

struct SummaryBar: View {
    let model: ScanModel
    @State private var showDetails = false

    var body: some View {
        let r = model.result
        HStack(alignment: .firstTextBaseline, spacing: 22) {
            Stat(value: Format.bytes(model.trashBytes), label: "recuperables")
            Stat(value: "\(r?.groups.count ?? 0)", label: "grupos")
            Stat(value: "\(r?.filesScanned ?? 0)", label: "archivos revisados")
            Stat(value: Format.seconds(model.elapsed), label: "tiempo")
            Spacer()
            let photoLibs = r?.skipped.filter { $0.reason == .photosLibrary }.count ?? 0
            let errors = r?.errors.count ?? 0
            if photoLibs + errors > 0 {
                Button {
                    showDetails = true
                } label: {
                    Label(notice(photoLibs: photoLibs, errors: errors), systemImage: "info.circle")
                }
                .buttonStyle(.link)
                .popover(isPresented: $showDetails, arrowEdge: .bottom) { DetailsPopover(result: r) }
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
    }

    private func notice(photoLibs: Int, errors: Int) -> String {
        var parts: [String] = []
        if photoLibs > 0 {
            parts.append(photoLibs == 1 ? String(localized: "1 fototeca excluida") : String(localized: "\(photoLibs) fototecas excluidas"))
        }
        if errors > 0 { parts.append(String(localized: "\(errors) sin leer")) }
        return parts.joined(separator: " · ")
    }
}

struct Stat: View {
    let value: String
    let label: LocalizedStringKey
    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value).font(.title3.weight(.semibold)).monospacedDigit()
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
    }
}

struct DetailsPopover: View {
    let result: ScanResult?
    var body: some View {
        let libs = result?.skipped.filter { $0.reason == .photosLibrary } ?? []
        let errors = result?.errors ?? []
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                if !libs.isEmpty {
                    Text("Fototecas de Fotos excluidas").font(.headline)
                    Text("Para los duplicados de dentro, usa el álbum Duplicados de la app Fotos.")
                        .font(.caption).foregroundStyle(.secondary)
                    ForEach(libs, id: \.self) { Text(Format.path($0.path)).font(.callout).textSelection(.enabled) }
                }
                if !errors.isEmpty {
                    Text("No se pudieron leer").font(.headline).padding(.top, libs.isEmpty ? 0 : 6)
                    ForEach(errors.prefix(200), id: \.self) { e in
                        VStack(alignment: .leading) {
                            Text(Format.path(e.path)).font(.callout).textSelection(.enabled)
                            Text(e.message).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    if errors.count > 200 { Text("…y \(errors.count - 200) más").foregroundStyle(.secondary) }
                }
            }
            .padding()
        }
        .frame(width: 460, height: 320)
    }
}

struct GroupSection: View {
    let model: ScanModel
    let group: DuplicateGroup
    @Binding var preview: URL?

    var body: some View {
        let keeper = model.keeper(in: group)
        let excluded = model.isExcluded(group)
        Section {
            ForEach(group.files, id: \.self) { file in
                FileRow(file: file, group: group, isKeeper: file == keeper, excluded: excluded) {
                    model.setKeeper(file, in: group)
                }
                .contentShape(Rectangle())
                .onTapGesture(count: 2) { preview = file.url }
                .contextMenu {
                    Button("Conservar este") { model.setKeeper(file, in: group) }
                    Button("Vista rápida") { preview = file.url }
                    Button("Mostrar en el Finder") { NSWorkspace.shared.activateFileViewerSelecting([file.url]) }
                    Button("Copiar ruta") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(file.path, forType: .string)
                    }
                }
            }
        } header: {
            HStack {
                Text("\(group.files.count) copias · \(Format.bytes(group.size)) cada una")
                if model.isManual(group) {
                    Text("elegido a mano").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Toggle("No tocar", isOn: Binding(
                    get: { model.isExcluded(group) },
                    set: { model.setExcluded($0, group) }))
                    .toggleStyle(.checkbox)
                    .help("Este grupo no se moverá a la Papelera")
                Text("Recuperable: \(Format.bytes(model.isExcluded(group) ? 0 : model.reclaimable(in: group)))")
                    .monospacedDigit()
                    .strikethrough(model.isExcluded(group))
            }
        }
    }
}

struct FileRow: View {
    let file: FileRecord
    let group: DuplicateGroup
    let isKeeper: Bool
    var excluded = false
    let choose: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Button(action: choose) {
                Image(systemName: isKeeper ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isKeeper ? Color.green : Color.secondary)
            }
            .buttonStyle(.borderless)
            .help(isKeeper ? "Este se queda" : "Conservar este en lugar del marcado")
            .accessibilityLabel(isKeeper ? "Se queda: \(file.url.lastPathComponent)" : "Conservar \(file.url.lastPathComponent)")

            Thumbnail(url: file.url)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(file.url.lastPathComponent).fontWeight(isKeeper ? .semibold : .regular)
                    if isKeeper { Badge(text: "SE QUEDA", color: .green) }
                    else if !excluded && file.linkCount <= 1 { Badge(text: "a la Papelera", color: .secondary) }
                    if file.linkCount > 1 { Badge(text: "enlace duro", color: .orange) }
                    if let p = file.privateSize, p < file.size / 2 { Badge(text: "clon APFS", color: .blue) }
                }
                Text(Format.path(file.url.deletingLastPathComponent().path))
                    .font(.caption).foregroundStyle(.secondary)
                    .lineLimit(1).truncationMode(.middle)
                    .help(file.path)
            }
            Spacer(minLength: 12)
            VStack(alignment: .trailing, spacing: 2) {
                Text("Creado \(Format.date(file.creationDate))")
                Text("Modificado \(Format.date(file.modificationDate))")
            }
            .font(.caption).foregroundStyle(.secondary).monospacedDigit()
        }
        .padding(.vertical, 2)
        .opacity(excluded ? 0.45 : (isKeeper ? 1 : 0.85))
    }
}

struct Badge: View {
    let text: LocalizedStringKey
    let color: Color
    var body: some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 5).padding(.vertical, 1)
            .background(color.opacity(0.15), in: Capsule())
            .foregroundStyle(color)
    }
}
