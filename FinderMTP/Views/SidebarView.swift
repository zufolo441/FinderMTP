import SwiftUI

/// Barra laterale: telefoni collegati, memorie e preferiti del telefono aperto.
struct SidebarView: View {
    @EnvironmentObject private var model: BrowserModel
    @EnvironmentObject private var monitor: DeviceMonitor

    enum Item: Hashable {
        case device(UInt64)
        case place(String)
    }

    private var selection: Binding<Item?> {
        Binding {
            guard let device = model.device, model.connectionState != .disconnected else { return nil }
            guard model.isConnected else { return .device(device.id) }
            let path = model.currentPath
            if model.storages.contains(where: { $0.path == path }) || model.quickLinks.contains(path)
                || model.bookmarks.contains(path) {
                return .place(path)
            }
            return .device(device.id)
        } set: { newValue in
            switch newValue {
            case .device(let id):
                if let device = monitor.devices.first(where: { $0.id == id }) {
                    if model.device?.id == id, model.isConnected {
                        model.navigate(to: "/")
                    } else {
                        model.connect(device)
                    }
                }
            case .place(let path):
                model.navigate(to: path)
            case nil:
                break
            }
        }
    }

    var body: some View {
        List(selection: selection) {
            Section("Dispositivi") {
                if monitor.devices.isEmpty {
                    Label("Nessun telefono", systemImage: "smartphone")
                        .foregroundStyle(.secondary)
                        .selectionDisabled()
                }
                ForEach(monitor.devices) { device in
                    DeviceRow(device: device)
                        .tag(Item.device(device.id))
                        .contextMenu {
                            if model.device?.id == device.id {
                                Button("Espelli") { model.eject() }
                            } else {
                                Button("Apri") { model.connect(device) }
                            }
                        }
                }
            }

            if model.isConnected && !model.storages.isEmpty {
                Section("Posizioni") {
                    ForEach(model.storages) { storage in
                        Label(storage.name, systemImage: storage.isRemovable ? "sdcard" : "internaldrive")
                            .help(storage.storageHelp)
                            .tag(Item.place(storage.path))
                    }
                }

                if !model.quickLinks.isEmpty || !model.bookmarks.isEmpty {
                    Section("Preferiti") {
                        ForEach(model.quickLinks, id: \.self) { path in
                            Label(LocalizedStringKey((path as NSString).lastPathComponent),
                                  systemImage: Self.symbol(forStandardFolder: (path as NSString).lastPathComponent))
                                .help(path)
                                .tag(Item.place(path))
                        }
                        ForEach(model.bookmarks.filter { !model.quickLinks.contains($0) }, id: \.self) { path in
                            Label((path as NSString).lastPathComponent, systemImage: "folder")
                                .help(path)
                                .tag(Item.place(path))
                                .contextMenu {
                                    Button("Rimuovi dai preferiti") { model.toggleBookmark(path) }
                                }
                        }
                    }
                }
            }
        }
        .listStyle(.sidebar)
    }

    static func symbol(forStandardFolder name: String) -> String {
        switch name {
        case "DCIM": return "camera"
        case "Download": return "arrow.down.circle"
        case "Pictures": return "photo"
        case "Documents": return "doc"
        case "Music": return "music.note"
        case "Movies": return "film"
        default: return "folder"
        }
    }
}

private struct DeviceRow: View {
    let device: MTPDeviceRef
    @EnvironmentObject private var model: BrowserModel

    private var isActive: Bool { model.device?.id == device.id }

    var body: some View {
        HStack(spacing: 4) {
            Label {
                Text(isActive && !model.deviceName.isEmpty ? model.deviceName : device.displayName).lineLimit(1)
            } icon: {
                Image(systemName: "smartphone")
            }
            Spacer(minLength: 4)
            if isActive && model.connectionState == .connecting {
                ProgressView().controlSize(.mini)
            } else if isActive && model.isConnected {
                Button {
                    model.eject()
                } label: {
                    Image(systemName: "eject.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Espelli")
            }
        }
        .help(device.displayName)
    }
}

extension RemoteItem {
    var storageHelp: String {
        guard let capacity, let freeSpace else { return name }
        let free = ByteCountFormatter.string(fromByteCount: Int64(clamping: freeSpace), countStyle: .file)
        let total = ByteCountFormatter.string(fromByteCount: Int64(clamping: capacity), countStyle: .file)
        return String(localized: "\(free) disponibili su \(total)")
    }
}
