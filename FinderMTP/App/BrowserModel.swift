import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Stato di una finestra del browser: telefono collegato, cartella corrente, selezione, trasferimenti.
@MainActor
final class BrowserModel: ObservableObject {
    enum ViewMode: String {
        case icons, list
    }

    enum ConnectionState: Equatable {
        case disconnected, connecting, connected
    }

    enum ActiveSheet: Identifiable {
        case newFolder
        case rename(RemoteItem)
        case goToFolder
        case about

        var id: String {
            switch self {
            case .newFolder: return "newFolder"
            case .rename(let item): return "rename-\(item.id)"
            case .goToFolder: return "goToFolder"
            case .about: return "about"
            }
        }
    }

    struct ErrorAlert: Identifiable {
        let id = UUID()
        let title: String
        let message: String
        /// Il telefono è occupato da un'altra app: l'avviso propone di liberarlo.
        var busyDevice: MTPDeviceRef?
        /// Avviso "telefono bloccato": si chiude da solo quando il telefono viene sbloccato.
        var isLockNotice = false
    }

    struct UploadConflict: Identifiable {
        let id = UUID()
        let urls: [URL]
        let conflicting: [String]
        let directory: String
    }

    // MARK: - Stato pubblicato

    @Published private(set) var connectionState: ConnectionState = .disconnected
    @Published private(set) var device: MTPDeviceRef?
    @Published private(set) var deviceModel = ""
    @Published private(set) var storages: [RemoteItem] = [] {
        didSet { storagesChanged(from: oldValue) }
    }
    @Published private(set) var quickLinks: [String] = []
    @Published private(set) var currentPath = "/"
    @Published private(set) var homePath = "/"
    @Published private(set) var items: [RemoteItem] = []
    @Published private(set) var isLoading = false
    @Published private(set) var canGoBack = false
    @Published private(set) var canGoForward = false
    @Published private(set) var bookmarks: [String] = []

    @Published var selection = Set<RemoteItem.ID>()
    @Published var sortOrder: [KeyPathComparator<RemoteItem>] = [
        KeyPathComparator(\RemoteItem.name, comparator: .localizedStandard),
    ]
    @Published var searchText = ""
    @Published var viewMode: ViewMode {
        didSet { UserDefaults.standard.set(viewMode.rawValue, forKey: "viewMode") }
    }
    @Published var showHidden: Bool {
        didSet { UserDefaults.standard.set(showHidden, forKey: "showHidden") }
    }
    @Published var showInspector = false
    @Published var showTransfers = false

    @Published var activeSheet: ActiveSheet?
    @Published var errorAlert: ErrorAlert?
    @Published var deleteCandidates: [RemoteItem] = []
    @Published var uploadConflict: UploadConflict?
    @Published private(set) var transfers: [Transfer] = []

    // MARK: - Stato interno

    private var fileSystem: MTPFileSystem?
    /// La finestra che mostra questo browser (per portarla in primo piano dal menu di stato).
    weak var window: NSWindow?
    private var connectTask: Task<Void, Never>?
    /// Controlla periodicamente se il telefono bloccato è stato sbloccato.
    private var unlockWatch: Task<Void, Never>?
    private var backStack: [String] = []
    private var forwardStack: [String] = []
    private var loadToken = 0
    private var previewCache: [String: (modified: Date?, url: URL)] = [:]
    /// Telefoni scollegati a mano: non vengono ricollegati in automatico finché restano attaccati.
    private var manuallyEjected = Set<UInt64>()

    /// Cartelle standard di Android mostrate nella barra laterale, se esistono.
    static let standardFolders = ["DCIM", "Download", "Pictures", "Documents", "Music", "Movies"]

    init() {
        viewMode = ViewMode(rawValue: UserDefaults.standard.string(forKey: "viewMode") ?? "") ?? .list
        showHidden = UserDefaults.standard.bool(forKey: "showHidden")
    }

    // MARK: - Proprietà derivate

    var isConnected: Bool { connectionState == .connected }

    var displayedItems: [RemoteItem] {
        var list = items
        if !showHidden { list.removeAll { $0.isHidden } }
        let query = searchText.trimmingCharacters(in: .whitespaces)
        if !query.isEmpty {
            list = list.filter { $0.name.localizedCaseInsensitiveContains(query) }
        }
        return list.sorted(using: sortOrder)
    }

    var selectedItems: [RemoteItem] {
        items.filter { selection.contains($0.id) }
    }

    var visibleTransfers: [Transfer] { transfers.filter(\.isVisible) }
    var hasRunningTransfers: Bool { visibleTransfers.contains { $0.isRunning } }

    var deviceName: String {
        let model = deviceModel.trimmingCharacters(in: .whitespaces)
        return model.isEmpty ? (device?.displayName ?? "") : model
    }

    var windowTitle: String {
        guard device != nil, connectionState != .disconnected else { return "Finder MTP" }
        if connectionState == .connecting { return deviceName }
        return currentPath == "/" ? deviceName : (currentPath as NSString).lastPathComponent
    }

    var windowSubtitle: String {
        guard connectionState == .connected else { return "" }
        return currentPath == "/" ? "" : deviceName
    }

    var pathComponents: [(name: String, path: String)] {
        var result: [(String, String)] = [(deviceName, "/")]
        var acc = ""
        for part in currentPath.split(separator: "/") {
            acc += "/" + part
            result.append((String(part), acc))
        }
        return result
    }

    /// Spazio della memoria in cui si trova la cartella corrente.
    var currentStorage: RemoteItem? {
        guard let first = RemoteItem.components(of: currentPath).first else { return nil }
        return storages.first { $0.name == first }
    }

    // MARK: - Collegamento

    /// Collega automaticamente il primo telefono disponibile (se la finestra è libera).
    func autoConnect(_ devices: [MTPDeviceRef]) {
        manuallyEjected.formIntersection(devices.map(\.id))
        if let current = device, !devices.contains(where: { $0.id == current.id }) {
            deviceRemoved()
        }
        guard connectionState == .disconnected, errorAlert == nil else { return }
        if let candidate = devices.first(where: { !manuallyEjected.contains($0.id) && !WindowRegistry.shared.isInUse($0.id) }) {
            connect(candidate)
        }
    }

    func connect(_ target: MTPDeviceRef) {
        if let current = device, current.id == target.id, connectionState != .disconnected {
            if isConnected { navigate(to: homePath) }
            return
        }
        if WindowRegistry.shared.isInUse(target.id, byOtherThan: self) {
            errorAlert = ErrorAlert(title: String(localized: "“\(target.displayName)” è già aperto in un'altra finestra"),
                                    message: String(localized: "Un telefono può essere usato da una sola finestra alla volta."))
            return
        }
        disconnect()
        manuallyEjected.remove(target.id)
        device = target
        connectionState = .connecting
        WindowRegistry.shared.claim(target.id, by: self)
        StatusCenter.shared.set(.opening, for: target.id)

        connectTask = Task { [weak self] in
            do {
                guard let service = target.copyService() else { throw USBError(kind: .notFound) }
                defer { IOObjectRelease(service) }
                let fs = try await MTPFileSystem.open(service: service)
                guard let self, !Task.isCancelled, self.device?.id == target.id else {
                    await fs.close()
                    return
                }
                self.fileSystem = fs
                fs.onDisconnect { [weak self] in
                    Task { @MainActor in self?.connectionLost(fs) }
                }
                self.deviceModel = fs.deviceInfo.model
                self.storages = await fs.storageItems
                self.connectionState = .connected
                StatusCenter.shared.set(self.storages.isEmpty ? .warning(String(localized: "Telefono bloccato")) : .open,
                                        for: target.id)
                self.bookmarks = BookmarkStore.bookmarks(for: target.persistentKey)
                self.backStack = []
                self.forwardStack = []
                self.updateHistoryFlags()

                if self.storages.isEmpty {
                    self.homePath = "/"
                    await self.load("/", history: .none)
                    if self.storages.isEmpty {
                        self.errorAlert = ErrorAlert(title: String(localized: "Il telefono è bloccato"),
                                                     message: MTPError(kind: .noStorage).localizedDescription,
                                                     isLockNotice: true)
                        self.watchForUnlock(fs)
                    }
                } else {
                    self.homePath = self.storages.count == 1 ? self.storages[0].path : "/"
                    await self.load(self.homePath, history: .none)
                    await self.loadQuickLinks()
                }
            } catch {
                guard let self, !Task.isCancelled, self.device?.id == target.id else { return }
                self.connectionFailed(target, error: error)
            }
        }
    }

    private func connectionFailed(_ target: MTPDeviceRef, error: Error) {
        fileSystem = nil
        device = nil
        connectionState = .disconnected
        WindowRegistry.shared.release(target.id, by: self)
        manuallyEjected.insert(target.id)
        if let usb = error as? USBError, usb.isBusy {
            StatusCenter.shared.set(.warning(String(localized: "In uso da un'altra app")), for: target.id)
            errorAlert = ErrorAlert(
                title: String(localized: "“\(target.displayName)” è in uso da un'altra app"),
                message: String(localized: "Chiudi Acquisizione Immagine, Foto, Android File Transfer o altre app che usano il telefono, poi riprova.\n\nSpesso è il servizio di sistema “ptpcamerad” a occuparlo: Finder MTP può chiuderlo per te."),
                busyDevice: target)
            return
        }
        StatusCenter.shared.set(.error(ErrorText.describe(error)), for: target.id)
        errorAlert = ErrorAlert(title: String(localized: "Impossibile accedere a “\(target.displayName)”"),
                                message: ErrorText.describe(error))
    }

    /// Chiude ptpcamerad (che macOS avvia per importare le foto) e riprova a collegarsi.
    func freeDeviceAndRetry(_ target: MTPDeviceRef) {
        errorAlert = nil
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/killall")
        task.arguments = ["ptpcamerad"]
        task.standardOutput = FileHandle.nullDevice
        task.standardError = FileHandle.nullDevice
        try? task.run()
        task.waitUntilExit()
        // ptpcamerad viene riavviato da launchd: prova subito ad aprire il telefono.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            self?.connect(target)
        }
    }

    /// Porta in primo piano la finestra.
    func bringToFront() {
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    func retry(_ target: MTPDeviceRef) {
        errorAlert = nil
        connect(target)
    }

    private func connectionLost(_ fs: MTPFileSystem) {
        guard fileSystem === fs, connectionState == .connected, let target = device else { return }
        disconnect()
        manuallyEjected.insert(target.id)
        StatusCenter.shared.set(.error(String(localized: "Collegamento interrotto")), for: target.id)
        errorAlert = ErrorAlert(title: String(localized: "Collegamento interrotto"),
                                message: String(localized: "La comunicazione con “\(target.displayName)” si è interrotta. Ricollega il telefono o selezionalo nella barra laterale per riprovare."))
    }

    private func deviceRemoved() {
        let hadTransfers = hasRunningTransfers
        disconnect()
        if hadTransfers {
            errorAlert = ErrorAlert(title: String(localized: "Il telefono è stato scollegato"),
                                    message: String(localized: "I trasferimenti in corso sono stati interrotti."))
        }
    }

    /// Scollega (espelle) il telefono da questa finestra.
    func eject() {
        if let id = device?.id { manuallyEjected.insert(id) }
        disconnect()
    }

    func disconnect() {
        connectTask?.cancel()
        connectTask = nil
        unlockWatch?.cancel()
        unlockWatch = nil
        for t in transfers where t.isRunning { t.cancel() }
        if let fileSystem {
            Task { await fileSystem.close() }
        }
        if let id = device?.id {
            WindowRegistry.shared.release(id, by: self)
            StatusCenter.shared.clear(id)
        }
        fileSystem = nil
        device = nil
        deviceModel = ""
        connectionState = .disconnected
        storages = []
        quickLinks = []
        bookmarks = []
        items = []
        selection = []
        currentPath = "/"
        backStack = []
        forwardStack = []
        updateHistoryFlags()
    }

    /// Tiene allineato lo stato nella barra di stato con le memorie visibili:
    /// nessuna memoria = telefono bloccato (giallo), altrimenti aperto (verde).
    private func storagesChanged(from old: [RemoteItem]) {
        guard connectionState == .connected, let id = device?.id else { return }
        if storages.isEmpty {
            StatusCenter.shared.set(.warning(String(localized: "Telefono bloccato")), for: id)
            return
        }
        StatusCenter.shared.set(.open, for: id)
        guard old.isEmpty else { return }
        // Il telefono è appena stato sbloccato.
        unlockWatch?.cancel()
        unlockWatch = nil
        if errorAlert?.isLockNotice == true { errorAlert = nil }
        homePath = storages.count == 1 ? storages[0].path : "/"
        if currentPath == "/" && homePath != "/" { navigate(to: homePath) }
        Task { await loadQuickLinks() }
    }

    /// Finché il telefono resta bloccato, ricontrolla le memorie ogni 2 secondi.
    private func watchForUnlock(_ fs: MTPFileSystem) {
        unlockWatch?.cancel()
        unlockWatch = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                guard !Task.isCancelled, let self, self.fileSystem === fs, self.storages.isEmpty else { return }
                if let updated = try? await fs.reloadStorages(), !updated.isEmpty {
                    guard !Task.isCancelled, self.fileSystem === fs else { return }
                    self.storages = updated.map(fs.item(for:))
                    if self.currentPath == "/" { self.items = self.storages }
                    return
                }
            }
        }
    }

    private func loadQuickLinks() async {
        guard let fs = fileSystem, let primary = storages.first else { return }
        let names = Set(((try? await fs.list(primary.path)) ?? []).filter(\.isDirectory).map(\.name))
        quickLinks = Self.standardFolders.filter { names.contains($0) }.map { RemoteItem.join(primary.path, $0) }
    }

    // MARK: - Navigazione

    private enum HistoryMode { case push, back, forward, none }

    func navigate(to path: String) {
        Task { await load(normalize(path), history: .push) }
    }

    func goBack() {
        guard let target = backStack.last else { return }
        Task { await load(target, history: .back) }
    }

    func goForward() {
        guard let target = forwardStack.last else { return }
        Task { await load(target, history: .forward) }
    }

    func goUp() {
        guard isConnected, currentPath != "/" else { return }
        let previous = currentPath
        Task {
            if await load(RemoteItem.parent(of: previous), history: .push) {
                selection = [previous]
            }
        }
    }

    func goHome() { navigate(to: homePath) }

    func refresh() {
        guard isConnected else { return }
        let keep = selection
        Task {
            if let fs = fileSystem, let updated = try? await fs.reloadStorages() {
                storages = updated.map(fs.item(for:))
            }
            if await load(currentPath, history: .none) {
                selection = keep.filter { id in items.contains { $0.id == id } }
            }
        }
    }

    @discardableResult
    private func load(_ path: String, history: HistoryMode) async -> Bool {
        guard let fileSystem else { return false }
        loadToken += 1
        let token = loadToken
        isLoading = true
        defer { if token == loadToken { isLoading = false } }

        do {
            let list = try await fileSystem.list(path)
            guard token == loadToken else { return false }

            switch history {
            case .push:
                if path != currentPath {
                    backStack.append(currentPath)
                    forwardStack.removeAll()
                }
            case .back:
                forwardStack.append(currentPath)
                backStack.removeLast()
            case .forward:
                backStack.append(currentPath)
                forwardStack.removeLast()
            case .none:
                break
            }
            currentPath = path
            items = list
            if path == "/" { storages = list }
            selection = []
            searchText = ""
            updateHistoryFlags()
            return true
        } catch {
            guard token == loadToken, connectionState == .connected else { return false }
            errorAlert = ErrorAlert(title: String(localized: "Impossibile aprire “\((path as NSString).lastPathComponent)”"),
                                    message: ErrorText.describe(error))
            return false
        }
    }

    private func updateHistoryFlags() {
        canGoBack = !backStack.isEmpty
        canGoForward = !forwardStack.isEmpty
    }

    /// Percorsi digitati dall'utente: relativi alla cartella corrente; "~" è la memoria principale.
    private func normalize(_ raw: String) -> String {
        var path = raw.trimmingCharacters(in: .whitespaces)
        if path == "~" { return homePath }
        if path.hasPrefix("~/") { path = RemoteItem.join(storages.first?.path ?? "/", String(path.dropFirst(2))) }
        if !path.hasPrefix("/") { path = RemoteItem.join(currentPath, path) }
        var parts: [String] = []
        for part in RemoteItem.components(of: path) {
            if part == "." { continue }
            if part == ".." { _ = parts.popLast(); continue }
            parts.append(part)
        }
        return "/" + parts.joined(separator: "/")
    }

    // MARK: - Apertura

    func open(ids: Set<RemoteItem.ID>) {
        let targets = items.filter { ids.contains($0.id) }
        if targets.count == 1, let item = targets.first, item.isDirectory {
            navigate(to: item.path)
            return
        }
        for item in targets where !item.isDirectory {
            openFile(item)
        }
    }

    func open(_ item: RemoteItem) {
        open(ids: [item.id])
    }

    func openSelection() {
        open(ids: selection)
    }

    /// Copia il file in una cartella temporanea e lo apre con l'app predefinita.
    func openFile(_ item: RemoteItem) {
        withLocalCopy(of: item) { url in
            NSWorkspace.shared.open(url)
        }
    }

    /// Spazio: apre o chiude l'anteprima rapida; nel pannello si passa agli altri file della cartella con le frecce.
    func quickLookSelection() {
        let quickLook = QuickLookController.shared
        if quickLook.isVisible {
            quickLook.close()
            return
        }
        guard let item = selectedItems.first else { return }
        if item.isDirectory {
            showInspector = true
            return
        }
        let files = displayedItems.filter { !$0.isDirectory && !$0.isStorage }
        quickLook.show(files, startingAt: item, for: self)
    }

    func withLocalCopy(of item: RemoteItem, then action: @escaping @MainActor (URL) -> Void) {
        let cacheKey = "\(device?.persistentKey ?? ""):\(item.path)"
        if let cached = previewCache[cacheKey], cached.modified == item.modified,
           FileManager.default.fileExists(atPath: cached.url.path) {
            action(cached.url)
            return
        }
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("FinderMTP", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let local = dir.appendingPathComponent(item.name)
        let large = (item.size ?? 0) > 5_000_000
        runTransfer(name: item.name, direction: .download, total: item.size, localURL: local, visible: large) { fs, counter in
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try await fs.downloadFile(item.path, to: local, progress: counter)
        } onSuccess: { [weak self] in
            self?.previewCache[cacheKey] = (item.modified, local)
            action(local)
        }
    }

    // MARK: - Copia sul Mac

    func downloadSelection(to directory: URL? = nil) {
        let targets = selectedItems.filter { !$0.isStorage }
        guard !targets.isEmpty else { return }
        let dest = directory ?? FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0]
        for item in targets {
            download(item, into: dest)
        }
        showTransfers = true
    }

    func downloadSelectionChoosingFolder() {
        guard !selection.isEmpty else { return }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = String(localized: "Copia qui")
        panel.message = String(localized: "Scegli dove copiare gli elementi selezionati")
        panel.directoryURL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
        if panel.runModal() == .OK, let url = panel.url {
            downloadSelection(to: url)
        }
    }

    private func download(_ item: RemoteItem, into directory: URL) {
        let local = Self.uniqueURL(in: directory, name: item.name)
        runTransfer(name: item.name, direction: .download, total: item.isDirectory ? nil : item.size, localURL: local) { fs, counter in
            try await fs.download(item, to: local, progress: counter)
        }
    }

    static func uniqueURL(in directory: URL, name: String) -> URL {
        var url = directory.appendingPathComponent(name)
        let base = (name as NSString).deletingPathExtension
        let ext = (name as NSString).pathExtension
        var n = 2
        while FileManager.default.fileExists(atPath: url.path) {
            let candidate = ext.isEmpty ? "\(base) \(n)" : "\(base) \(n).\(ext)"
            url = directory.appendingPathComponent(candidate)
            n += 1
        }
        return url
    }

    /// Fornitore per il trascinamento verso il Finder: copia il file al momento del rilascio.
    func dragProvider(for item: RemoteItem) -> NSItemProvider? {
        guard !item.isDirectory, let fs = fileSystem else { return nil }
        let provider = NSItemProvider()
        provider.suggestedName = item.name
        provider.registerFileRepresentation(forTypeIdentifier: item.contentType.identifier,
                                            fileOptions: [], visibility: .all) { completion in
            let progress = Progress(totalUnitCount: 1)
            Task.detached {
                do {
                    let dir = FileManager.default.temporaryDirectory
                        .appendingPathComponent("FinderMTP-drag", isDirectory: true)
                        .appendingPathComponent(UUID().uuidString, isDirectory: true)
                    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                    let local = dir.appendingPathComponent(item.name)
                    try await fs.downloadFile(item.path, to: local, progress: nil)
                    progress.completedUnitCount = 1
                    completion(local, false, nil)
                } catch {
                    completion(nil, false, error)
                }
            }
            return progress
        }
        return provider
    }

    // MARK: - Copia sul telefono

    var canUploadHere: Bool { isConnected && currentPath != "/" }

    func chooseFilesToUpload() {
        guard canUploadHere else { return }
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.prompt = String(localized: "Copia sul telefono")
        panel.message = String(localized: "Scegli i file o le cartelle da copiare in “\((currentPath as NSString).lastPathComponent)”")
        if panel.runModal() == .OK {
            upload(panel.urls)
        }
    }

    func upload(_ urls: [URL], to directory: String? = nil) {
        let dir = directory ?? currentPath
        guard isConnected, !urls.isEmpty, dir != "/" else { return }
        if dir == currentPath {
            let existing = Set(items.map(\.name))
            let conflicting = urls.map(\.lastPathComponent).filter { existing.contains($0) }
            if !conflicting.isEmpty {
                uploadConflict = UploadConflict(urls: urls, conflicting: conflicting, directory: dir)
                return
            }
        }
        performUpload(urls, to: dir)
    }

    func resolveUploadConflict(replace: Bool) {
        guard let conflict = uploadConflict else { return }
        uploadConflict = nil
        let urls = replace ? conflict.urls : conflict.urls.filter { !conflict.conflicting.contains($0.lastPathComponent) }
        performUpload(urls, to: conflict.directory)
    }

    private func performUpload(_ urls: [URL], to dir: String) {
        guard !urls.isEmpty else { return }
        for url in urls {
            let size = Self.totalSize(of: url)
            runTransfer(name: url.lastPathComponent, direction: .upload, total: size, localURL: url) { fs, counter in
                try await fs.upload(url, toDirectory: dir, progress: counter)
            } onSuccess: { [weak self] in
                if self?.currentPath == dir { self?.refresh() }
            }
        }
        showTransfers = true
    }

    /// Dimensione totale di un file o di una cartella del Mac (per la barra di avanzamento).
    private static func totalSize(of url: URL) -> UInt64? {
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) else { return nil }
        if !isDir.boolValue {
            return (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map { UInt64($0) }
        }
        var total: UInt64 = 0
        let enumerator = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey])
        while let child = enumerator?.nextObject() as? URL {
            if let values = try? child.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]),
               values.isRegularFile == true, child.lastPathComponent != ".DS_Store" {
                total += UInt64(values.fileSize ?? 0)
            }
        }
        return total
    }

    // MARK: - Trasferimenti

    @discardableResult
    private func runTransfer(
        name: String,
        direction: Transfer.Direction,
        total: UInt64?,
        localURL: URL?,
        visible: Bool = true,
        operation: @escaping @Sendable (MTPFileSystem, ProgressCounter) async throws -> Void,
        onSuccess: (@MainActor () -> Void)? = nil
    ) -> Transfer {
        let transfer = Transfer(name: name, direction: direction, totalBytes: total, localURL: localURL, isVisible: visible)
        transfers.insert(transfer, at: 0)
        let counter = ProgressCounter { [weak transfer] value in
            Task { @MainActor in
                if transfer?.isRunning == true { transfer?.transferred = value }
            }
        }
        guard let fileSystem else {
            transfer.status = .failed(String(localized: "Nessun telefono collegato"))
            return transfer
        }
        transfer.task = Task {
            do {
                try await operation(fileSystem, counter)
                transfer.transferred = counter.value
                transfer.status = .completed
                onSuccess?()
            } catch {
                if Task.isCancelled || error is CancellationError {
                    transfer.status = .cancelled
                } else {
                    transfer.status = .failed(ErrorText.describe(error))
                    if !transfer.isVisible {
                        errorAlert = ErrorAlert(title: String(localized: "Impossibile aprire “\(name)”"),
                                                message: ErrorText.describe(error))
                    }
                }
            }
            if !transfer.isVisible {
                transfers.removeAll { $0.id == transfer.id }
            }
        }
        return transfer
    }

    func clearFinishedTransfers() {
        transfers.removeAll { !$0.isRunning }
    }

    // MARK: - Gestione file

    func beginNewFolder() {
        guard canUploadHere else { return }
        activeSheet = .newFolder
    }

    func createFolder(named rawName: String) {
        let name = rawName.trimmingCharacters(in: .whitespaces)
        guard let fileSystem, !name.isEmpty else { return }
        guard Self.isValidName(name) else {
            errorAlert = ErrorAlert(title: String(localized: "Nome non valido"), message: Self.invalidNameMessage)
            return
        }
        if items.contains(where: { $0.name == name }) {
            errorAlert = ErrorAlert(title: String(localized: "Il nome “\(name)” è già in uso"),
                                    message: String(localized: "Scegli un nome diverso."))
            return
        }
        let path = RemoteItem.join(currentPath, name)
        Task {
            do {
                try await fileSystem.createDirectory(path)
                if await load(currentPath, history: .none) {
                    selection = [path]
                }
            } catch {
                errorAlert = ErrorAlert(title: String(localized: "Impossibile creare la cartella “\(name)”"),
                                        message: ErrorText.describe(error))
            }
        }
    }

    func beginRename() {
        guard selection.count == 1, let item = selectedItems.first, !item.isStorage else { return }
        activeSheet = .rename(item)
    }

    func rename(_ item: RemoteItem, to rawName: String) {
        let name = rawName.trimmingCharacters(in: .whitespaces)
        guard let fileSystem, !name.isEmpty, name != item.name else { return }
        guard Self.isValidName(name) else {
            errorAlert = ErrorAlert(title: String(localized: "Nome non valido"), message: Self.invalidNameMessage)
            return
        }
        if items.contains(where: { $0.name == name }) {
            errorAlert = ErrorAlert(title: String(localized: "Il nome “\(name)” è già in uso"),
                                    message: String(localized: "Scegli un nome diverso."))
            return
        }
        let newPath = RemoteItem.join(RemoteItem.parent(of: item.path), name)
        Task {
            do {
                try await fileSystem.rename(item.path, to: newPath)
                if await load(currentPath, history: .none) {
                    selection = [newPath]
                }
            } catch {
                errorAlert = ErrorAlert(title: String(localized: "Impossibile rinominare “\(item.name)”"),
                                        message: ErrorText.describe(error))
            }
        }
    }

    private static func isValidName(_ name: String) -> Bool {
        name != "." && name != ".." && !name.contains("/") && !name.contains(where: { "\\:*?\"<>|".contains($0) })
    }

    private static var invalidNameMessage: String {
        String(localized: "Il nome non può contenere i caratteri / \\ : * ? \" < > |")
    }

    func beginDelete() {
        let targets = selectedItems.filter { !$0.isStorage }
        guard !targets.isEmpty else { return }
        deleteCandidates = targets
    }

    func confirmDelete() {
        let targets = deleteCandidates
        deleteCandidates = []
        guard let fileSystem, !targets.isEmpty else { return }
        isLoading = true
        Task {
            var failures: [String] = []
            for item in targets {
                do {
                    try await fileSystem.remove(item)
                } catch {
                    failures.append("\(item.name): \(ErrorText.describe(error))")
                }
            }
            await load(currentPath, history: .none)
            if !failures.isEmpty {
                errorAlert = ErrorAlert(title: String(localized: "Alcuni elementi non sono stati eliminati"),
                                        message: failures.joined(separator: "\n"))
            }
        }
    }

    // MARK: - Varie

    func copyPathOfSelection() {
        let paths = selectedItems.map(\.path)
        let text = paths.isEmpty ? currentPath : paths.joined(separator: "\n")
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    func toggleBookmarkForCurrentFolder() {
        guard let device else { return }
        let path = selectedItems.count == 1 && selectedItems[0].isDirectory ? selectedItems[0].path : currentPath
        toggleBookmark(path, deviceKey: device.persistentKey)
    }

    func toggleBookmark(_ path: String, deviceKey: String? = nil) {
        guard let key = deviceKey ?? device?.persistentKey, path != "/" else { return }
        BookmarkStore.toggle(path, for: key)
        bookmarks = BookmarkStore.bookmarks(for: key)
    }

    func isBookmarked(_ path: String) -> Bool {
        bookmarks.contains(path)
    }
}

/// Preferiti, ricordati per ciascun telefono.
enum BookmarkStore {
    private static let key = "bookmarks.v1"

    static func bookmarks(for device: String) -> [String] {
        let all = UserDefaults.standard.dictionary(forKey: key) as? [String: [String]] ?? [:]
        return all[device] ?? []
    }

    static func toggle(_ path: String, for device: String) {
        var all = UserDefaults.standard.dictionary(forKey: key) as? [String: [String]] ?? [:]
        var list = all[device] ?? []
        if let index = list.firstIndex(of: path) {
            list.remove(at: index)
        } else {
            list.append(path)
        }
        all[device] = list
        UserDefaults.standard.set(all, forKey: key)
    }
}

/// Finestre aperte e telefono usato da ciascuna: un telefono può stare in una sola finestra
/// (MTP ammette un solo programma alla volta).
@MainActor
final class WindowRegistry {
    static let shared = WindowRegistry()
    private var owners: [UInt64: ObjectIdentifier] = [:]
    private var models: [WeakModel] = []

    private struct WeakModel {
        weak var model: BrowserModel?
    }

    func isInUse(_ id: UInt64) -> Bool { owners[id] != nil }

    func isInUse(_ id: UInt64, byOtherThan model: BrowserModel) -> Bool {
        guard let owner = owners[id] else { return false }
        return owner != ObjectIdentifier(model)
    }

    func claim(_ id: UInt64, by model: BrowserModel) {
        owners[id] = ObjectIdentifier(model)
    }

    func release(_ id: UInt64, by model: BrowserModel) {
        if owners[id] == ObjectIdentifier(model) { owners.removeValue(forKey: id) }
    }

    // MARK: Finestre

    func register(_ model: BrowserModel) {
        models.removeAll { $0.model == nil || $0.model === model }
        models.append(WeakModel(model: model))
    }

    func unregister(_ model: BrowserModel) {
        models.removeAll { $0.model == nil || $0.model === model }
    }

    var openModels: [BrowserModel] { models.compactMap(\.model) }

    /// La finestra che ha aperto il telefono, se c'è.
    func model(showing id: UInt64) -> BrowserModel? {
        openModels.first { $0.device?.id == id }
    }

    /// Una finestra aperta senza telefono, riutilizzabile.
    var idleModel: BrowserModel? {
        openModels.first { $0.connectionState == .disconnected && $0.window?.isVisible == true }
    }
}

/// Testi degli errori da mostrare all'utente.
enum ErrorText {
    static func describe(_ error: Error) -> String {
        if error is CancellationError { return String(localized: "Operazione annullata.") }
        if let e = error as? CocoaError {
            switch e.code {
            case .fileNoSuchFile, .fileReadNoSuchFile:
                return String(localized: "L'elemento non esiste più sul telefono.")
            default:
                break
            }
        }
        return error.localizedDescription
    }
}
