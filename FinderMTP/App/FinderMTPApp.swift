import SwiftUI

@main
struct FinderMTPApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var monitor = DeviceMonitor.shared

    init() {
        DeviceMonitor.shared.start()
    }

    var body: some Scene {
        WindowGroup("Finder MTP", id: "browser") {
            BrowserWindow()
                .environmentObject(monitor)
        }
        .defaultSize(width: 1000, height: 620)
        .windowToolbarStyle(.unified)
        .commands {
            BrowserCommands()
        }
    }
}

/// Voci dei menu (Archivio, Vista, Vai, Dispositivo) collegate alla finestra attiva.
struct BrowserCommands: Commands {
    @FocusedObject private var model: BrowserModel?

    private var connected: Bool { model?.isConnected ?? false }
    private var hasSelection: Bool { !(model?.selection.isEmpty ?? true) }

    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button("Informazioni su Finder MTP") { model?.activeSheet = .about }
                .disabled(model == nil)
        }

        CommandGroup(replacing: .help) {
            Button("Guida di Finder MTP") { NSWorkspace.shared.open(AppInfo.guideURL) }
                .keyboardShortcut("?", modifiers: .command)
            Divider()
            Button("Comprami un caffè") { NSWorkspace.shared.open(AppInfo.coffeeURL) }
        }

        CommandGroup(after: .newItem) {
            Button("Nuova cartella") { model?.beginNewFolder() }
                .keyboardShortcut("n", modifiers: [.command, .shift])
                .disabled(!(model?.canUploadHere ?? false))
            Divider()
            Button("Apri") { model?.openSelection() }
                .keyboardShortcut(.downArrow, modifiers: .command)
                .disabled(!hasSelection)
            Button("Anteprima rapida") { model?.quickLookSelection() }
                .keyboardShortcut("y", modifiers: .command)
                .disabled(!hasSelection)
            Button("Ottieni informazioni") { model?.showInspector.toggle() }
                .keyboardShortcut("i", modifiers: .command)
                .disabled(model == nil)
            Divider()
            Button("Copia sul Mac") { model?.downloadSelection() }
                .keyboardShortcut("s", modifiers: [.command, .option])
                .disabled(!hasSelection)
            Button("Copia sul Mac in…") { model?.downloadSelectionChoosingFolder() }
                .disabled(!hasSelection)
            Button("Copia sul telefono…") { model?.chooseFilesToUpload() }
                .keyboardShortcut("u", modifiers: .command)
                .disabled(!(model?.canUploadHere ?? false))
            Divider()
            Button("Rinomina…") { model?.beginRename() }
                .disabled(model?.selection.count != 1)
            Button("Elimina") { model?.beginDelete() }
                .keyboardShortcut(.delete, modifiers: .command)
                .disabled(!hasSelection)
        }

        CommandGroup(after: .pasteboard) {
            Button("Copia percorso") { model?.copyPathOfSelection() }
                .keyboardShortcut("c", modifiers: [.command, .option])
                .disabled(!connected)
        }

        CommandGroup(before: .toolbar) {
            Button("Come icone") { model?.viewMode = .icons }
                .keyboardShortcut("1", modifiers: .command)
            Button("Come elenco") { model?.viewMode = .list }
                .keyboardShortcut("2", modifiers: .command)
            Divider()
            Button(model?.showHidden == true ? LocalizedStringKey("Nascondi file nascosti")
                                              : LocalizedStringKey("Mostra file nascosti")) {
                model?.showHidden.toggle()
            }
            .keyboardShortcut(".", modifiers: [.command, .shift])
            Button("Aggiorna") { model?.refresh() }
                .keyboardShortcut("r", modifiers: .command)
                .disabled(!connected)
            Divider()
        }

        CommandMenu("Vai") {
            Button("Indietro") { model?.goBack() }
                .keyboardShortcut("[", modifiers: .command)
                .disabled(!(model?.canGoBack ?? false))
            Button("Avanti") { model?.goForward() }
                .keyboardShortcut("]", modifiers: .command)
                .disabled(!(model?.canGoForward ?? false))
            Button("Cartella superiore") { model?.goUp() }
                .keyboardShortcut(.upArrow, modifiers: .command)
                .disabled(!connected)
            Divider()
            Button("Memoria principale") { model?.goHome() }
                .keyboardShortcut("h", modifiers: [.command, .shift])
                .disabled(!connected)
            ForEach(BrowserModel.standardFolders, id: \.self) { folder in
                Button(LocalizedStringKey(folder)) { model?.navigate(to: "~/" + folder) }
                    .disabled(!connected)
            }
            Divider()
            Button("Vai alla cartella…") { model?.activeSheet = .goToFolder }
                .keyboardShortcut("g", modifiers: [.command, .shift])
                .disabled(!connected)
        }

        CommandMenu("Dispositivo") {
            Button("Cerca di nuovo i telefoni") { DeviceMonitor.shared.rescan() }
            Divider()
            Button("Espelli") { model?.eject() }
                .keyboardShortcut("e", modifiers: .command)
                .disabled(model?.connectionState == .disconnected || model == nil)
        }
    }
}
