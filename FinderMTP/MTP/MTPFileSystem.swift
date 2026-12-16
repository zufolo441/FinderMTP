import Foundation
import IOKit

/// Vista "a percorsi" del contenuto del telefono, usata dal browser.
///
/// I percorsi hanno la forma `/<Memoria>/cartella/file`: il primo livello sono le memorie del
/// telefono (memoria interna, scheda SD). Tutte le operazioni MTP passano da una coda seriale:
/// i download a blocchi lasciano spazio alle altre richieste (si può navigare mentre si scarica).
final class MTPFileSystem: @unchecked Sendable {
    struct Storage: Sendable {
        let info: MTPStorageInfo
        let name: String
        var path: String { "/" + name }
    }

    enum Target {
        case root
        case storage(Storage)
        case object(Storage, MTPObject)
    }

    let queue: DispatchQueue
    private let connection: MTPConnection
    private var storages: [Storage] = []
    private var nodes: [String: MTPObject] = [:]
    private var disconnectHandler: (@Sendable () -> Void)?
    private var broken = false

    /// Dimensione dei blocchi di lettura.
    static let chunkSize: UInt64 = 4 << 20

    private(set) var deviceInfo = MTPDeviceInfo()

    init(transport: MTPTransport, queue: DispatchQueue) {
        self.queue = queue
        self.connection = MTPConnection(transport: transport)
    }

    /// Apre l'interfaccia USB, la sessione MTP e legge le memorie.
    static func open(service: io_service_t) async throws -> MTPFileSystem {
        let queue = DispatchQueue(label: "FinderMTP.device", qos: .userInitiated)
        IOObjectRetain(service)
        return try await withCheckedThrowingContinuation { continuation in
            queue.async {
                defer { IOObjectRelease(service) }
                do {
                    let transport = try USBTransport(service: service, queue: queue)
                    let fs = MTPFileSystem(transport: transport, queue: queue)
                    try fs.openSync()
                    continuation.resume(returning: fs)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    /// Da chiamare sulla coda.
    func openSync() throws {
        do {
            try connection.open()
        } catch {
            connection.close()
            throw error
        }
        deviceInfo = connection.deviceInfo
        try loadStorages()
    }

    func onDisconnect(_ handler: @escaping @Sendable () -> Void) {
        queue.async { self.disconnectHandler = handler }
    }

    func close() async {
        await withCheckedContinuation { continuation in
            queue.async {
                self.connection.close()
                continuation.resume()
            }
        }
    }

    // MARK: - Esecuzione sulla coda

    /// Esegue `work` sulla coda MTP; l'annullamento del Task imposta il CancelToken.
    private func run<T>(_ work: @escaping (CancelToken) throws -> T) async throws -> T {
        let token = CancelToken()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<T, Error>) in
                queue.async {
                    if token.isCancelled {
                        continuation.resume(throwing: CancellationError())
                        return
                    }
                    if self.broken {
                        continuation.resume(throwing: MTPError(kind: .notConnected))
                        return
                    }
                    do {
                        continuation.resume(returning: try work(token))
                    } catch {
                        self.noteFailure(error)
                        continuation.resume(throwing: error)
                    }
                }
            }
        } onCancel: {
            token.cancel()
        }
    }

    /// Un errore USB o di protocollo lascia la sessione in uno stato incerto: la consideriamo chiusa.
    private func noteFailure(_ error: Error) {
        let fatal: Bool
        if error is USBError {
            fatal = true
        } else if let e = error as? MTPError, case .protocolViolation = e.kind {
            fatal = true
        } else {
            fatal = false
        }
        guard fatal, !broken else { return }
        broken = true
        connection.close()
        disconnectHandler?()
    }

    // MARK: - Memorie

    private func loadStorages() throws {
        let ids = try connection.storageIDs()
        var result: [Storage] = []
        var used = Set<String>()
        for id in ids {
            guard let info = try? connection.storageInfo(id) else { continue }
            var name = info.displayName.replacingOccurrences(of: "/", with: "∕")
            var n = 2
            while used.contains(name) {
                name = "\(info.displayName) \(n)"
                n += 1
            }
            used.insert(name)
            result.append(Storage(info: info, name: name))
        }
        storages = result
    }

    /// Memorie disponibili (rilette dal dispositivo: si aggiornano anche spazio libero e telefono sbloccato).
    func reloadStorages() async throws -> [Storage] {
        try await run { _ in
            try self.loadStorages()
            return self.storages
        }
    }

    // MARK: - Risoluzione dei percorsi (sulla coda)

    private func storage(named name: String) throws -> Storage {
        if let s = storages.first(where: { $0.name == name }) { return s }
        // Il telefono potrebbe essere stato sbloccato da poco: rileggi le memorie.
        try loadStorages()
        if let s = storages.first(where: { $0.name == name }) { return s }
        throw CocoaError(.fileNoSuchFile)
    }

    private func resolve(_ path: String, cancel: CancelToken?) throws -> Target {
        let parts = RemoteItem.components(of: path)
        guard let first = parts.first else { return .root }
        let storage = try storage(named: first)
        guard parts.count > 1 else { return .storage(storage) }

        var currentPath = storage.path
        var parentHandle: UInt32 = 0xFFFF_FFFF
        var object: MTPObject?
        for part in parts.dropFirst() {
            let childPath = RemoteItem.join(currentPath, part)
            if nodes[childPath] == nil {
                _ = try listChildren(storage: storage, parent: parentHandle, path: currentPath, cancel: cancel)
            }
            guard let found = nodes[childPath] else { throw CocoaError(.fileNoSuchFile) }
            object = found
            parentHandle = found.handle
            currentPath = childPath
        }
        return .object(storage, object!)
    }

    private func listChildren(storage: Storage, parent: UInt32, path: String, cancel: CancelToken?) throws -> [MTPObject] {
        let children = try connection.children(storage: storage.info.id, parent: parent, cancel: cancel)
        let prefix = path + "/"
        nodes = nodes.filter { !$0.key.hasPrefix(prefix) }
        for child in children where !child.name.isEmpty {
            nodes[prefix + child.name] = child
        }
        return children
    }

    private func forget(_ path: String) {
        nodes.removeValue(forKey: path)
        let prefix = path + "/"
        nodes = nodes.filter { !$0.key.hasPrefix(prefix) }
    }

    private func item(for object: MTPObject, in dir: String) -> RemoteItem {
        RemoteItem(name: object.name, path: RemoteItem.join(dir, object.name),
                   kind: object.isFolder ? .directory : .file,
                   size: object.isFolder ? nil : object.size,
                   modified: object.modified, created: object.created)
    }

    func item(for storage: Storage) -> RemoteItem {
        RemoteItem(name: storage.name, path: storage.path, kind: .storage, size: nil, modified: nil,
                   capacity: storage.info.capacity, freeSpace: storage.info.freeSpace,
                   isRemovable: storage.info.isRemovable)
    }

    // MARK: - Operazioni sui file

    var storageItems: [RemoteItem] {
        get async {
            (try? await run { _ in self.storages.map(self.item(for:)) }) ?? []
        }
    }

    func list(_ path: String) async throws -> [RemoteItem] {
        try await run { cancel in
            switch try self.resolve(path, cancel: cancel) {
            case .root:
                try self.loadStorages()
                return self.storages.map(self.item(for:))
            case .storage(let storage):
                return try self.listChildren(storage: storage, parent: 0xFFFF_FFFF, path: storage.path, cancel: cancel)
                    .filter { !$0.name.isEmpty }
                    .map { self.item(for: $0, in: storage.path) }
            case .object(let storage, let object):
                guard object.isFolder else { throw CocoaError(.fileReadInvalidFileName) }
                let canonical = path.hasSuffix("/") ? String(path.dropLast()) : path
                return try self.listChildren(storage: storage, parent: object.handle, path: canonical, cancel: cancel)
                    .filter { !$0.name.isEmpty }
                    .map { self.item(for: $0, in: canonical) }
            }
        }
    }

    func exists(_ path: String) async -> Bool {
        (try? await run { cancel in _ = try self.resolve(path, cancel: cancel) }) != nil
    }

    func createDirectory(_ path: String) async throws {
        try await run { cancel in
            let name = (path as NSString).lastPathComponent
            let (storage, parent) = try self.container(of: RemoteItem.parent(of: path), cancel: cancel)
            _ = try self.connection.createFolder(storage: storage.info.id, parent: parent, name: name)
            self.forget(path)
            _ = try? self.resolve(path, cancel: cancel)
        }
    }

    /// Memoria e handle della cartella che conterrà un nuovo elemento.
    private func container(of dir: String, cancel: CancelToken?) throws -> (Storage, UInt32) {
        switch try resolve(dir, cancel: cancel) {
        case .root:
            throw MTPError(kind: .noStorage)
        case .storage(let storage):
            return (storage, 0xFFFF_FFFF)
        case .object(let storage, let object):
            guard object.isFolder else { throw CocoaError(.fileWriteInvalidFileName) }
            return (storage, object.handle)
        }
    }

    func rename(_ path: String, to newPath: String) async throws {
        try await run { cancel in
            guard case .object(_, let object) = try self.resolve(path, cancel: cancel) else {
                throw MTPError.response(0x2005, operation: PTPOperation.setObjectPropValue)
            }
            try self.connection.rename(object.handle, to: (newPath as NSString).lastPathComponent)
            self.forget(path)
            self.forget(newPath)
        }
    }

    func remove(_ item: RemoteItem) async throws {
        try await run { cancel in
            guard case .object(let storage, let object) = try self.resolve(item.path, cancel: cancel) else {
                throw MTPError.response(0x2005, operation: PTPOperation.deleteObject)
            }
            try self.deleteRecursively(object, storage: storage, path: item.path, cancel: cancel)
            self.forget(item.path)
        }
    }

    private func deleteRecursively(_ object: MTPObject, storage: Storage, path: String, cancel: CancelToken) throws {
        do {
            try connection.delete(object.handle)
        } catch let error as MTPError where object.isFolder && error.responseCode != nil {
            // Alcuni dispositivi non eliminano le cartelle piene: svuotale prima.
            for child in try listChildren(storage: storage, parent: object.handle, path: path, cancel: cancel) {
                try cancel.check()
                try deleteRecursively(child, storage: storage, path: RemoteItem.join(path, child.name), cancel: cancel)
            }
            try connection.delete(object.handle)
        }
    }

    // MARK: - Download

    /// Scarica un file o una cartella (ricorsivamente).
    func download(_ item: RemoteItem, to localURL: URL, progress: ProgressCounter?) async throws {
        if item.isDirectory {
            try FileManager.default.createDirectory(at: localURL, withIntermediateDirectories: true)
            for child in try await list(item.path) {
                try Task.checkCancellation()
                try await download(child, to: localURL.appendingPathComponent(child.name), progress: progress)
            }
        } else {
            try await downloadFile(item.path, to: localURL, progress: progress)
            if let modified = item.modified {
                try? FileManager.default.setAttributes([.modificationDate: modified], ofItemAtPath: localURL.path)
            }
        }
    }

    func downloadFile(_ path: String, to localURL: URL, progress: ProgressCounter?) async throws {
        let object: MTPObject = try await run { cancel in
            guard case .object(_, let object) = try self.resolve(path, cancel: cancel), !object.isFolder else {
                throw CocoaError(.fileReadNoSuchFile)
            }
            return object
        }
        let fm = FileManager.default
        guard fm.createFile(atPath: localURL.path, contents: nil) else { throw CocoaError(.fileWriteUnknown) }
        let handle = try FileHandle(forWritingTo: localURL)
        var completed = false
        defer {
            try? handle.close()
            if !completed { try? fm.removeItem(at: localURL) }
        }
        let sink: (Data) throws -> Void = { chunk in
            try handle.write(contentsOf: chunk)
            progress?.add(UInt64(chunk.count))
        }

        let partial = try await run { _ in self.connection.supportsPartialRead(size: object.size) }
        if partial {
            var offset: UInt64 = 0
            while offset < object.size {
                try Task.checkCancellation()
                let length = UInt32(min(Self.chunkSize, object.size - offset))
                let start = offset
                let received = try await run { cancel in
                    try self.connection.readPartial(object.handle, offset: start, length: length, cancel: cancel, sink: sink)
                }
                guard received > 0 else { throw MTPError.protocolViolation("lettura parziale vuota") }
                offset += received
            }
        } else {
            try await run { cancel in
                try self.connection.readWhole(object.handle, cancel: cancel, sink: sink)
            }
        }
        completed = true
    }

    // MARK: - Upload

    /// Carica un file o una cartella del Mac (ricorsivamente) nella cartella `directory` del telefono.
    /// Un elemento con lo stesso nome viene sostituito.
    func upload(_ localURL: URL, toDirectory directory: String, progress: ProgressCounter?) async throws {
        let name = localURL.lastPathComponent
        let target = RemoteItem.join(directory, name)
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: localURL.path, isDirectory: &isDir) else {
            throw CocoaError(.fileReadNoSuchFile)
        }

        if isDir.boolValue {
            // Riusa la cartella se esiste già, altrimenti creala.
            let existing: MTPObject? = try await run { cancel in
                if case .object(_, let o) = try? self.resolve(target, cancel: cancel) { return o }
                return nil
            }
            if existing?.isFolder != true {
                if existing != nil { try await removePath(target) }
                try await createDirectory(target)
            }
            let children = try FileManager.default.contentsOfDirectory(at: localURL, includingPropertiesForKeys: nil)
            for child in children where child.lastPathComponent != ".DS_Store" {
                try Task.checkCancellation()
                try await upload(child, toDirectory: target, progress: progress)
            }
            return
        }

        try Task.checkCancellation()
        let values = try localURL.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        let size = UInt64(values.fileSize ?? 0)
        let modified = values.contentModificationDate
        if await exists(target) { try await removePath(target) }

        // Il trasferimento di un file avviene in un'unica transazione MTP: un annullamento
        // viene applicato alla fine del file (che poi viene eliminato).
        try await run { cancel in
            let (storage, parent) = try self.container(of: directory, cancel: nil)
            let file = try FileHandle(forReadingFrom: localURL)
            defer { try? file.close() }
            let handle = try self.connection.sendObject(storage: storage.info.id, parent: parent, name: name,
                                                        size: size, modified: modified) { wanted in
                let data = try file.read(upToCount: wanted) ?? Data()
                progress?.add(UInt64(data.count))
                return data
            }
            self.forget(target)
            if cancel.isCancelled {
                try? self.connection.delete(handle)
            }
        }
        try Task.checkCancellation()
    }

    private func removePath(_ path: String) async throws {
        let name = (path as NSString).lastPathComponent
        let item = RemoteItem(name: name, path: path, kind: .file, size: nil, modified: nil)
        try await remove(item)
    }
}
