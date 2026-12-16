import SwiftUI

/// Pannello "Ottieni informazioni".
struct InspectorView: View {
    @EnvironmentObject private var model: BrowserModel

    var body: some View {
        let selected = model.selectedItems
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if !model.isConnected {
                    placeholder("Nessun telefono aperto")
                } else if selected.count == 1 {
                    details(selected[0])
                } else if selected.count > 1 {
                    multiple(selected)
                } else {
                    folderSummary
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func placeholder(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity)
            .padding(.top, 40)
    }

    @ViewBuilder
    private func details(_ item: RemoteItem) -> some View {
        HStack(alignment: .center, spacing: 10) {
            FileIcon(item: item, size: 48)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name)
                    .font(.headline)
                    .lineLimit(3)
                    .textSelection(.enabled)
                Text(item.isDirectory ? item.kindDescription : "\(item.kindDescription) – \(item.sizeDescription)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        Divider()
        if item.isStorage {
            StorageInfo(item: item)
        } else {
            InfoSection(title: "Generali") {
                InfoRow(label: "Tipo:", value: item.kindDescription)
                if !item.isDirectory, let size = item.size {
                    InfoRow(label: "Dimensione:",
                            value: String(localized: "\(item.sizeDescription) (\(size.formatted()) byte)"))
                }
                InfoRow(label: "Posizione:", value: RemoteItem.parent(of: item.path))
                if item.created != nil {
                    InfoRow(label: "Creato:", value: Formatters.fullDate(item.created))
                }
                InfoRow(label: "Modificato:", value: Formatters.fullDate(item.modified))
            }
            InfoSection(title: "Percorso completo") {
                Text(item.path)
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
            }
        }
        HStack {
            if item.isDirectory {
                Button("Apri") { model.open(item) }
            } else {
                Button("Copia sul Mac") { model.downloadSelection() }
                Button("Apri") { model.open(item) }
            }
        }
        .padding(.top, 4)
    }

    @ViewBuilder
    private func multiple(_ items: [RemoteItem]) -> some View {
        let files = items.filter { !$0.isDirectory }
        let total = files.compactMap(\.size).reduce(0, +)
        Text("\(items.count) elementi")
            .font(.headline)
        Divider()
        InfoSection(title: "Generali") {
            InfoRow(label: "Cartelle:", value: "\(items.count - files.count)")
            InfoRow(label: "File:", value: "\(files.count)")
            InfoRow(label: "Dimensione file:",
                    value: ByteCountFormatter.string(fromByteCount: Int64(clamping: total), countStyle: .file))
        }
    }

    @ViewBuilder
    private var folderSummary: some View {
        HStack(spacing: 10) {
            Image(systemName: "smartphone")
                .font(.system(size: 34, weight: .light))
                .foregroundStyle(Color.accentColor)
                .frame(width: 48, height: 48)
            VStack(alignment: .leading, spacing: 2) {
                Text(model.windowTitle).font(.headline)
                Text(model.deviceName)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        Divider()
        if model.currentPath != "/" {
            InfoSection(title: "Cartella corrente") {
                InfoRow(label: "Percorso:", value: model.currentPath, monospaced: true)
                InfoRow(label: "Elementi:", value: "\(model.items.count)")
                let size = model.items.filter { !$0.isDirectory }.compactMap(\.size).reduce(0, +)
                InfoRow(label: "File (totale):",
                        value: ByteCountFormatter.string(fromByteCount: Int64(clamping: size), countStyle: .file))
            }
        }
        if let storage = model.currentStorage {
            StorageInfo(item: storage)
        }
        Text("Seleziona un elemento per vederne le informazioni.")
            .font(.caption)
            .foregroundStyle(.secondary)
    }
}

/// Spazio occupato e disponibile di una memoria del telefono.
private struct StorageInfo: View {
    let item: RemoteItem

    var body: some View {
        InfoSection(title: "Memoria") {
            InfoRow(label: "Nome:", value: item.name)
            InfoRow(label: "Tipo:", value: item.isRemovable ? String(localized: "Rimovibile") : String(localized: "Interna"))
            if let capacity = item.capacity, let free = item.freeSpace {
                InfoRow(label: "Capacità:", value: format(capacity))
                InfoRow(label: "Disponibile:", value: format(free))
                InfoRow(label: "Utilizzato:", value: format(capacity >= free ? capacity - free : 0))
                if capacity > 0 {
                    ProgressView(value: Double(capacity - min(free, capacity)), total: Double(capacity))
                        .padding(.leading, 104)
                }
            }
        }
    }

    private func format(_ bytes: UInt64) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(clamping: bytes), countStyle: .file)
    }
}

private struct InfoSection<Content: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            content
        }
    }
}

private struct InfoRow: View {
    let label: LocalizedStringKey
    let value: String
    var monospaced = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(label)
                .foregroundStyle(.secondary)
                .frame(width: 96, alignment: .trailing)
            Text(value)
                .font(monospaced ? .system(.body, design: .monospaced) : .body)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.callout)
    }
}
