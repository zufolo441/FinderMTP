import SwiftUI
import UniformTypeIdentifiers

/// Area principale: contenuto della cartella + barra del percorso + barra di stato.
struct BrowserDetailView: View {
    @EnvironmentObject private var model: BrowserModel
    @State private var dropTargeted = false

    var body: some View {
        VStack(spacing: 0) {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            if model.isConnected {
                Divider()
                PathBarView()
                Divider()
                StatusBarView()
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model.connectionState {
        case .disconnected:
            WelcomeView()
        case .connecting:
            VStack(spacing: 12) {
                ProgressView()
                Text("Apertura di “\(model.device?.displayName ?? "")”…")
                    .foregroundStyle(.secondary)
                Text("Se non succede nulla, sblocca il telefono.")
                    .font(.callout)
                    .foregroundStyle(.tertiary)
                Button("Annulla") { model.eject() }
            }
        case .connected:
            folderContent
                .overlay {
                    if model.displayedItems.isEmpty && !model.isLoading {
                        Text(model.searchText.isEmpty ? LocalizedStringKey("Cartella vuota") : LocalizedStringKey("Nessun risultato"))
                            .font(.title3)
                            .foregroundStyle(.tertiary)
                            .allowsHitTesting(false)
                    }
                }
                .overlay(alignment: .top) {
                    if model.isLoading {
                        ProgressView()
                            .controlSize(.small)
                            .padding(8)
                            .allowsHitTesting(false)
                    }
                }
                .overlay {
                    if dropTargeted {
                        RoundedRectangle(cornerRadius: 6)
                            .strokeBorder(Color.accentColor, lineWidth: 3)
                            .padding(2)
                            .allowsHitTesting(false)
                    }
                }
                .dropDestination(for: URL.self) { urls, _ in
                    let files = urls.filter(\.isFileURL)
                    guard !files.isEmpty, model.canUploadHere else { return false }
                    model.upload(files)
                    return true
                } isTargeted: { dropTargeted = $0 }
        }
    }

    @ViewBuilder
    private var folderContent: some View {
        switch model.viewMode {
        case .list: FileListView()
        case .icons: FileIconView()
        }
    }
}

// MARK: - Vista elenco

struct FileListView: View {
    @EnvironmentObject private var model: BrowserModel

    var body: some View {
        Table(of: RemoteItem.self, selection: $model.selection, sortOrder: $model.sortOrder) {
            TableColumn("Nome", value: \.name, comparator: .localizedStandard) { item in
                HStack(spacing: 6) {
                    FileIcon(item: item, size: 16)
                    Text(item.name)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .foregroundStyle(item.isHidden ? .secondary : .primary)
                }
            }
            .width(min: 160, ideal: 300)

            TableColumn("Data di modifica", value: \.sortDate) { item in
                Text(Formatters.date(item.modified))
                    .foregroundStyle(.secondary)
            }
            .width(min: 110, ideal: 170)

            TableColumn("Dimensione", value: \.sortSize) { item in
                Text(item.sizeDescription)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .width(min: 60, ideal: 80)

            TableColumn("Tipo", value: \.kindDescription) { item in
                Text(item.kindDescription)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .width(min: 70, ideal: 130)

        } rows: {
            ForEach(model.displayedItems) { item in
                TableRow(item)
                    .itemProvider { model.dragProvider(for: item) }
                    .dropDestination(for: URL.self) { urls in
                        let files = urls.filter(\.isFileURL)
                        if item.isDirectory, !files.isEmpty { model.upload(files, to: item.path) }
                    }
            }
        }
        .tableStyle(.inset(alternatesRowBackgrounds: true))
        .contextMenu(forSelectionType: RemoteItem.ID.self) { ids in
            ItemContextMenu(ids: ids)
        } primaryAction: { ids in
            model.open(ids: ids)
        }
        .onKeyPress(.space) {
            model.quickLookSelection()
            return .handled
        }
    }
}

// MARK: - Vista a icone

struct FileIconView: View {
    @EnvironmentObject private var model: BrowserModel
    @FocusState private var focused: Bool

    private let columns = [GridItem(.adaptive(minimum: 96, maximum: 112), spacing: 8, alignment: .top)]

    var body: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 14) {
                ForEach(model.displayedItems) { item in
                    IconCell(item: item, selected: model.selection.contains(item.id))
                        .onTapGesture(count: 2) { model.open(item) }
                        .simultaneousGesture(TapGesture().onEnded { select(item) })
                        .contextMenu {
                            ItemContextMenu(ids: model.selection.contains(item.id) ? model.selection : [item.id])
                        }
                        .onDrag { model.dragProvider(for: item) ?? NSItemProvider() }
                }
            }
            .padding(16)
        }
        .background {
            Color(nsColor: .textBackgroundColor)
                .contentShape(Rectangle())
                .onTapGesture {
                    model.selection = []
                    focused = true
                }
        }
        .contextMenu { ItemContextMenu(ids: []) }
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onKeyPress(.space) {
            model.quickLookSelection()
            return .handled
        }
        .onKeyPress(.return) {
            model.openSelection()
            return .handled
        }
    }

    private func select(_ item: RemoteItem) {
        focused = true
        let flags = NSEvent.modifierFlags
        if flags.contains(.command) {
            if model.selection.contains(item.id) {
                model.selection.remove(item.id)
            } else {
                model.selection.insert(item.id)
            }
        } else if flags.contains(.shift), let anchor = model.selection.first {
            let list = model.displayedItems
            if let a = list.firstIndex(where: { $0.id == anchor }),
               let b = list.firstIndex(where: { $0.id == item.id }) {
                let range = min(a, b)...max(a, b)
                model.selection = Set(list[range].map(\.id))
            }
        } else {
            model.selection = [item.id]
        }
    }
}

private struct IconCell: View {
    let item: RemoteItem
    let selected: Bool

    var body: some View {
        VStack(spacing: 4) {
            FileIcon(item: item, size: 64)
                .padding(4)
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .fill(selected ? Color.secondary.opacity(0.22) : .clear)
                )
            Text(item.name)
                .font(.system(size: 12))
                .lineLimit(2)
                .truncationMode(.middle)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 4)
                .padding(.vertical, 1)
                .foregroundStyle(selected ? Color.white : (item.isHidden ? Color.secondary : Color.primary))
                .background(
                    RoundedRectangle(cornerRadius: 4)
                        .fill(selected ? Color.accentColor : .clear)
                )
        }
        .frame(width: 100)
        .contentShape(Rectangle())
        .help(item.name)
    }
}

// MARK: - Menu contestuale

struct ItemContextMenu: View {
    let ids: Set<RemoteItem.ID>
    @EnvironmentObject private var model: BrowserModel

    var body: some View {
        if ids.isEmpty {
            Button("Nuova cartella") { model.beginNewFolder() }
                .disabled(!model.canUploadHere)
            Button("Copia sul telefono…") { model.chooseFilesToUpload() }
                .disabled(!model.canUploadHere)
            Divider()
            Button("Ottieni informazioni") { model.showInspector = true }
            Button("Copia percorso") { model.copyPathOfSelection() }
            Divider()
            Toggle("Mostra file nascosti", isOn: $model.showHidden)
            Button("Aggiorna") { model.refresh() }
        } else {
            let single = ids.count == 1 ? model.items.first { ids.contains($0.id) } : nil
            Button("Apri") { model.open(ids: ids) }
            if single?.isDirectory == false {
                Button("Anteprima rapida") {
                    model.selection = ids
                    model.quickLookSelection()
                }
            }
            let onlyStorages = model.items.filter { ids.contains($0.id) }.allSatisfy(\.isStorage)
            if !onlyStorages {
                Divider()
                Button("Copia sul Mac") {
                    model.selection = ids
                    model.downloadSelection()
                }
                Button("Copia sul Mac in…") {
                    model.selection = ids
                    model.downloadSelectionChoosingFolder()
                }
                Divider()
                if let single {
                    Button("Rinomina…") { model.activeSheet = .rename(single) }
                }
                Button("Elimina…", role: .destructive) {
                    model.selection = ids
                    model.beginDelete()
                }
            }
            Divider()
            Button("Ottieni informazioni") {
                model.selection = ids
                model.showInspector = true
            }
            Button("Copia percorso") {
                model.selection = ids
                model.copyPathOfSelection()
            }
            if let single, single.isDirectory, !single.isStorage {
                Button(model.isBookmarked(single.path) ? LocalizedStringKey("Rimuovi dai preferiti")
                                                       : LocalizedStringKey("Aggiungi ai preferiti")) {
                    model.selection = ids
                    model.toggleBookmarkForCurrentFolder()
                }
            }
        }
    }
}

// MARK: - Barra del percorso e di stato

struct PathBarView: View {
    @EnvironmentObject private var model: BrowserModel

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 2) {
                let components = model.pathComponents
                ForEach(Array(components.enumerated()), id: \.element.path) { index, component in
                    Button {
                        model.navigate(to: component.path)
                    } label: {
                        Label(component.name, systemImage: Self.symbol(for: component.path, model: model))
                            .labelStyle(PathLabelStyle())
                    }
                    .buttonStyle(.plain)
                    .help(component.path)
                    if index < components.count - 1 {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 8, weight: .semibold))
                            .foregroundStyle(.tertiary)
                    }
                }
            }
            .padding(.horizontal, 10)
        }
        .frame(height: 24)
    }
}

extension PathBarView {
    @MainActor
    static func symbol(for path: String, model: BrowserModel) -> String {
        if path == "/" { return "smartphone" }
        if let storage = model.storages.first(where: { $0.path == path }) {
            return storage.isRemovable ? "sdcard" : "internaldrive"
        }
        return "folder.fill"
    }
}

private struct PathLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 3) {
            configuration.icon
                .font(.system(size: 10))
                .foregroundStyle(Color.accentColor)
            configuration.title
                .font(.system(size: 11))
                .lineLimit(1)
        }
        .padding(.horizontal, 3)
        .contentShape(Rectangle())
    }
}

struct StatusBarView: View {
    @EnvironmentObject private var model: BrowserModel

    var body: some View {
        let total = model.displayedItems.count
        let selected = model.selection.count
        HStack {
            Spacer()
            Text(summary(selected: selected, total: total))
            Spacer()
        }
        .font(.system(size: 11))
        .foregroundStyle(.secondary)
        .frame(height: 22)
        .background(.bar)
    }

    /// Come nel Finder: "14 elementi, 148,7 GB disponibili".
    private func summary(selected: Int, total: Int) -> String {
        let count: String
        if selected > 0 {
            count = String(localized: "\(selected) di \(total) selezionati")
        } else if total == 1 {
            count = String(localized: "1 elemento")
        } else {
            count = String(localized: "\(total) elementi")
        }
        guard let free = model.currentStorage?.freeSpace else { return count }
        let space = ByteCountFormatter.string(fromByteCount: Int64(clamping: free), countStyle: .file)
        return String(localized: "\(count), \(space) disponibili")
    }
}

// MARK: - Schermata iniziale

struct WelcomeView: View {
    @EnvironmentObject private var model: BrowserModel
    @EnvironmentObject private var monitor: DeviceMonitor

    private let columns = [GridItem(.adaptive(minimum: 150, maximum: 180), spacing: 12)]

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                Image(systemName: "smartphone")
                    .font(.system(size: 54, weight: .light))
                    .foregroundStyle(Color.accentColor)
                    .padding(.top, 50)
                Text(monitor.devices.isEmpty ? LocalizedStringKey("Collega un telefono Android")
                                             : LocalizedStringKey("Scegli un telefono"))
                    .font(.title2.weight(.semibold))

                if monitor.devices.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Step(number: 1, text: "Collega il telefono al Mac con un cavo USB.")
                        Step(number: 2, text: "Sblocca il telefono.")
                        Step(number: 3, text: "Tocca la notifica “Ricarica tramite USB” e scegli “Trasferimento file”.")
                    }
                    .frame(maxWidth: 420, alignment: .leading)
                    .padding(.top, 4)
                    Button("Cerca di nuovo") { monitor.rescan() }
                        .padding(.top, 6)
                } else {
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(monitor.devices) { device in
                            Button {
                                model.connect(device)
                            } label: {
                                VStack(spacing: 6) {
                                    Image(systemName: "smartphone")
                                        .font(.system(size: 26))
                                    Text(device.displayName)
                                        .font(.headline)
                                        .lineLimit(1)
                                    Text("Apri")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(12)
                                .background(RoundedRectangle(cornerRadius: 10).fill(.quaternary.opacity(0.6)))
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .frame(maxWidth: 560)
                    .padding(.top, 6)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(24)
        }
    }
}

private struct Step: View {
    let number: Int
    let text: LocalizedStringKey

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(number)")
                .font(.callout.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 22, height: 22)
                .background(Circle().fill(Color.accentColor))
            Text(text)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - Icone e formattazione

struct FileIcon: View {
    let item: RemoteItem
    let size: CGFloat

    var body: some View {
        Image(nsImage: IconProvider.icon(for: item))
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
    }
}

@MainActor
enum IconProvider {
    private static var cache: [String: NSImage] = [:]

    static func icon(for item: RemoteItem) -> NSImage {
        if item.isStorage {
            let key = item.isRemovable ? "storage.removable" : "storage.internal"
            if let cached = cache[key] { return cached }
            let image = NSWorkspace.shared.icon(for: .volume)
            cache[key] = image
            return image
        }
        let key = item.isDirectory ? "public.folder" : item.contentType.identifier
        if let cached = cache[key] { return cached }
        let image = NSWorkspace.shared.icon(for: item.isDirectory ? .folder : item.contentType)
        cache[key] = image
        return image
    }
}

enum Formatters {
    static func date(_ date: Date?) -> String {
        guard let date else { return "--" }
        let calendar = Calendar.current
        let time = date.formatted(date: .omitted, time: .shortened)
        if calendar.isDateInToday(date) { return String(localized: "Oggi, \(time)") }
        if calendar.isDateInYesterday(date) { return String(localized: "Ieri, \(time)") }
        return date.formatted(date: .abbreviated, time: .shortened)
    }

    static func fullDate(_ date: Date?) -> String {
        guard let date else { return "--" }
        return date.formatted(date: .complete, time: .standard)
    }
}
