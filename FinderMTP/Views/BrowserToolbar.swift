import SwiftUI

/// Barra strumenti in stile Finder, con il pulsante dei dispositivi collegati.
struct BrowserToolbar: ToolbarContent {
    @EnvironmentObject private var model: BrowserModel

    var body: some ToolbarContent {
        ToolbarItemGroup(placement: .navigation) {
            ControlGroup {
                Button {
                    model.goBack()
                } label: {
                    Label("Indietro", systemImage: "chevron.left")
                }
                .help("Mostra la posizione precedente")
                .disabled(!model.canGoBack)

                Button {
                    model.goForward()
                } label: {
                    Label("Avanti", systemImage: "chevron.right")
                }
                .help("Mostra la posizione successiva")
                .disabled(!model.canGoForward)
            }
            .controlGroupStyle(.navigation)
        }

        ToolbarItem(placement: .primaryAction) {
            Picker("Vista", selection: $model.viewMode) {
                Label("Icone", systemImage: "square.grid.2x2").tag(BrowserModel.ViewMode.icons)
                Label("Elenco", systemImage: "list.bullet").tag(BrowserModel.ViewMode.list)
            }
            .pickerStyle(.segmented)
            .labelStyle(.iconOnly)
            .help("Cambia la modalità di visualizzazione")
        }

        ToolbarItem(placement: .primaryAction) {
            Menu {
                ActionMenuItems()
            } label: {
                Label("Azioni", systemImage: "ellipsis.circle")
            }
            .menuIndicator(.hidden)
            .help("Azioni sugli elementi selezionati")
        }

        ToolbarItem(placement: .primaryAction) {
            Button {
                model.chooseFilesToUpload()
            } label: {
                Label("Copia sul telefono", systemImage: "square.and.arrow.up")
            }
            .help("Copia file o cartelle dal Mac al telefono")
            .disabled(!model.canUploadHere)
        }

        ToolbarItem(placement: .primaryAction) {
            Button {
                model.downloadSelection()
            } label: {
                Label("Copia sul Mac", systemImage: "square.and.arrow.down")
            }
            .help("Copia la selezione nella cartella Download del Mac")
            .disabled(model.selection.isEmpty)
        }

        ToolbarItem(placement: .primaryAction) {
            Button {
                model.showTransfers.toggle()
            } label: {
                Label("Trasferimenti", systemImage: model.hasRunningTransfers
                      ? "arrow.up.arrow.down.circle.fill" : "arrow.up.arrow.down.circle")
            }
            .help("Mostra i trasferimenti")
            .popover(isPresented: $model.showTransfers, arrowEdge: .bottom) {
                TransfersView()
                    .environmentObject(model)
            }
        }

        ToolbarItem(placement: .primaryAction) {
            DevicesToolbarButton()
        }

        ToolbarItem(placement: .primaryAction) {
            Button {
                model.showInspector.toggle()
            } label: {
                Label("Informazioni", systemImage: "info.circle")
            }
            .help("Mostra o nascondi il pannello informazioni")
        }

        ToolbarItem(placement: .primaryAction) {
            Button {
                model.activeSheet = .about
            } label: {
                Label("Informazioni su Finder MTP", systemImage: "info.bubble")
            }
            .help("Informazioni su Finder MTP: versione, autore, licenza")
        }
    }
}

/// Pulsante "Dispositivi": elenco dei telefoni collegati, apertura ed espulsione.
struct DevicesToolbarButton: View {
    @EnvironmentObject private var model: BrowserModel
    @EnvironmentObject private var monitor: DeviceMonitor

    var body: some View {
        Menu {
            if monitor.devices.isEmpty {
                Text("Nessun telefono collegato")
            } else {
                Section("Apri") {
                    ForEach(monitor.devices) { device in
                        Button {
                            model.connect(device)
                        } label: {
                            if model.device?.id == device.id {
                                Label(device.displayName, systemImage: "checkmark")
                            } else {
                                Text(device.displayName)
                            }
                        }
                    }
                }
            }
            Divider()
            Button("Cerca di nuovo i telefoni") { DeviceMonitor.shared.rescan() }
            if model.connectionState != .disconnected {
                Button("Espelli") { model.eject() }
            }
        } label: {
            Label("Dispositivi", systemImage: model.isConnected ? "smartphone" : "cable.connector")
        }
        .help("Telefoni collegati")
    }
}

/// Voci del menu Azioni (usate anche nei menu contestuali).
struct ActionMenuItems: View {
    @EnvironmentObject private var model: BrowserModel

    var body: some View {
        let hasSelection = !model.selection.isEmpty
        Group {
            Button("Nuova cartella") { model.beginNewFolder() }
                .disabled(!model.canUploadHere)
            Button("Copia sul telefono…") { model.chooseFilesToUpload() }
                .disabled(!model.canUploadHere)
            Divider()
            Button("Apri") { model.openSelection() }
                .disabled(!hasSelection)
            Button("Anteprima rapida") { model.quickLookSelection() }
                .disabled(!hasSelection)
            Button("Copia sul Mac") { model.downloadSelection() }
                .disabled(!hasSelection)
            Button("Copia sul Mac in…") { model.downloadSelectionChoosingFolder() }
                .disabled(!hasSelection)
            Divider()
            Button("Rinomina…") { model.beginRename() }
                .disabled(model.selection.count != 1)
            Button("Elimina…", role: .destructive) { model.beginDelete() }
                .disabled(!hasSelection)
            Divider()
            Button("Ottieni informazioni") { model.showInspector = true }
            Button("Copia percorso") { model.copyPathOfSelection() }
                .disabled(!model.isConnected)
            Button(model.isBookmarked(model.currentPath) ? LocalizedStringKey("Rimuovi dai preferiti")
                                                         : LocalizedStringKey("Aggiungi ai preferiti")) {
                model.toggleBookmarkForCurrentFolder()
            }
            .disabled(!model.canUploadHere)
            Divider()
            Toggle("Mostra file nascosti", isOn: $model.showHidden)
            Button("Aggiorna") { model.refresh() }
                .disabled(!model.isConnected)
        }
    }
}
