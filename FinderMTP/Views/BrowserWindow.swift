import SwiftUI
import QuickLook

/// Finestra principale in stile Finder: barra laterale, contenuto, barra strumenti.
struct BrowserWindow: View {
    @StateObject private var model = BrowserModel()
    @EnvironmentObject private var monitor: DeviceMonitor
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        NavigationSplitView {
            SidebarView()
                .navigationSplitViewColumnWidth(min: 170, ideal: 210, max: 320)
        } detail: {
            BrowserDetailView()
                .inspector(isPresented: $model.showInspector) {
                    InspectorView()
                        .inspectorColumnWidth(min: 240, ideal: 270, max: 360)
                }
        }
        .navigationTitle(model.windowTitle)
        .navigationSubtitle(model.windowSubtitle)
        .toolbar { BrowserToolbar() }
        .toolbarTitleMenu {
            if model.isConnected {
                ForEach(model.pathComponents.reversed(), id: \.path) { component in
                    Button {
                        model.navigate(to: component.path)
                    } label: {
                        Label(component.name, systemImage: component.path == "/" ? "smartphone" : "folder")
                    }
                }
            }
        }
        .searchable(text: $model.searchText, placement: .toolbar, prompt: "Cerca in questa cartella")
        .environmentObject(model)
        .focusedSceneObject(model)
        .sheet(item: $model.activeSheet) { sheet in
            SheetContent(sheet: sheet)
                .environmentObject(model)
        }
        .quickLookPreview($model.quickLookURL)
        .modifier(BrowserAlerts(model: model))
        .background(WindowReader { model.window = $0 })
        .onAppear {
            WindowRegistry.shared.register(model)
            WindowOpener.shared.action = openWindow
            if let requested = WindowOpener.shared.takePending() {
                model.connect(requested)
            } else {
                model.autoConnect(monitor.devices)
            }
        }
        .onChange(of: monitor.devices) {
            model.autoConnect(monitor.devices)
        }
        .onDisappear {
            model.disconnect()
            WindowRegistry.shared.unregister(model)
        }
    }
}

/// Contenuto dei fogli modali.
private struct SheetContent: View {
    let sheet: BrowserModel.ActiveSheet
    @EnvironmentObject private var model: BrowserModel

    var body: some View {
        switch sheet {
        case .newFolder:
            TextPromptView(
                title: "Nuova cartella",
                message: "Crea una cartella in “\((model.currentPath as NSString).lastPathComponent)”",
                initialText: String(localized: "cartella senza titolo"),
                confirmTitle: "Crea"
            ) { model.createFolder(named: $0) }
        case .rename(let item):
            TextPromptView(
                title: "Rinomina",
                message: "Nuovo nome per “\(item.name)”",
                initialText: item.name,
                confirmTitle: "Rinomina"
            ) { model.rename(item, to: $0) }
        case .goToFolder:
            TextPromptView(
                title: "Vai alla cartella",
                message: "Inserisci un percorso (es. ~/DCIM/Camera oppure /Scheda SD/Music)",
                initialText: model.currentPath,
                confirmTitle: "Vai"
            ) { model.navigate(to: $0) }
        case .about:
            AboutView()
        }
    }
}

/// Avvisi: errori, telefono occupato, conferma eliminazione, conflitti di copia.
private struct BrowserAlerts: ViewModifier {
    @ObservedObject var model: BrowserModel

    func body(content: Content) -> some View {
        content
            .alert(
                model.errorAlert?.title ?? "",
                isPresented: Binding(get: { model.errorAlert != nil }, set: { if !$0 { model.errorAlert = nil } }),
                presenting: model.errorAlert
            ) { alert in
                if let device = alert.busyDevice {
                    Button("Libera il telefono e riprova") { model.freeDeviceAndRetry(device) }
                    Button("Riprova") { model.retry(device) }
                    Button("Annulla", role: .cancel) { model.errorAlert = nil }
                } else {
                    Button("OK") { model.errorAlert = nil }
                }
            } message: { alert in
                Text(alert.message)
            }
            .background {
                Color.clear
                    .alert(
                        deleteTitle,
                        isPresented: Binding(get: { !model.deleteCandidates.isEmpty },
                                             set: { if !$0 { model.deleteCandidates = [] } })
                    ) {
                        Button("Elimina", role: .destructive) { model.confirmDelete() }
                        Button("Annulla", role: .cancel) { model.deleteCandidates = [] }
                    } message: {
                        Text("Gli elementi verranno eliminati definitivamente dal telefono. Questa azione non può essere annullata.")
                    }
            }
            .background {
                Color.clear
                    .alert(
                        conflictTitle,
                        isPresented: Binding(get: { model.uploadConflict != nil }, set: { _ in })
                    ) {
                        Button("Sostituisci") { model.resolveUploadConflict(replace: true) }
                        Button("Salta esistenti") { model.resolveUploadConflict(replace: false) }
                        Button("Annulla", role: .cancel) { model.uploadConflict = nil }
                    } message: {
                        Text("Gli elementi esistenti verranno sovrascritti se scegli “Sostituisci”.")
                    }
            }
    }

    private var deleteTitle: String {
        let c = model.deleteCandidates
        if c.count == 1 { return String(localized: "Vuoi eliminare “\(c[0].name)”?") }
        return String(localized: "Vuoi eliminare \(c.count) elementi?")
    }

    private var conflictTitle: String {
        guard let c = model.uploadConflict else { return "" }
        if c.conflicting.count == 1 { return String(localized: "Esiste già un elemento chiamato “\(c.conflicting[0])”.") }
        return String(localized: "\(c.conflicting.count) elementi esistono già in questa cartella.")
    }
}
