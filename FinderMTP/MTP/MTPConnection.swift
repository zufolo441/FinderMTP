import Foundation

/// Segnale di annullamento condiviso tra un Task e il codice bloccante che gira sulla coda MTP.
final class CancelToken: @unchecked Sendable {
    private let lock = NSLock()
    private var flag = false

    var isCancelled: Bool {
        lock.lock(); defer { lock.unlock() }
        return flag
    }

    func cancel() {
        lock.lock(); flag = true; lock.unlock()
    }

    func check() throws {
        if isCancelled { throw CancellationError() }
    }
}

struct PTPResponse {
    let code: UInt16
    let params: [UInt32]
}

/// Sessione MTP su un trasporto: transazioni comando → dati → risposta.
///
/// Non è thread-safe: tutte le chiamate devono avvenire sulla stessa coda seriale.
final class MTPConnection {
    private let transport: MTPTransport
    private var transactionID: UInt32 = 0
    private(set) var deviceInfo = MTPDeviceInfo()
    private(set) var isOpen = false

    /// Tempo massimo per un singolo trasferimento USB.
    var timeout: TimeInterval = 20

    static let sessionID: UInt32 = 1

    init(transport: MTPTransport) {
        self.transport = transport
    }

    // MARK: - Sessione

    func open() throws {
        var response = try transact(PTPOperation.openSession, params: [Self.sessionID])
        if response.code == PTPResponseCode.sessionAlreadyOpen {
            // Sessione rimasta aperta da un'esecuzione precedente: chiudila e riaprila.
            _ = try? transact(PTPOperation.closeSession)
            response = try transact(PTPOperation.openSession, params: [Self.sessionID])
            if response.code == PTPResponseCode.sessionAlreadyOpen {
                response = PTPResponse(code: PTPResponseCode.ok, params: [])
            }
        }
        try check(response, PTPOperation.openSession)
        isOpen = true
        var info = Data()
        try check(transact(PTPOperation.getDeviceInfo, receive: { info.append($0) }), PTPOperation.getDeviceInfo)
        deviceInfo = try MTPDeviceInfo(info)
    }

    func close() {
        if isOpen {
            isOpen = false
            _ = try? transact(PTPOperation.closeSession)
        }
        transport.close()
    }

    // MARK: - Operazioni

    func storageIDs() throws -> [UInt32] {
        let data = try request(PTPOperation.getStorageIDs)
        var r = PTPReader(data)
        // Gli ID con la parte bassa a zero indicano memorie non presenti.
        return try r.u32Array().filter { $0 & 0xFFFF != 0 }
    }

    func storageInfo(_ id: UInt32) throws -> MTPStorageInfo {
        try MTPStorageInfo(id: id, data: request(PTPOperation.getStorageInfo, params: [id]))
    }

    /// Handle dei figli diretti di `parent` (0xFFFFFFFF = radice della memoria).
    func objectHandles(storage: UInt32, parent: UInt32) throws -> [UInt32] {
        let data = try request(PTPOperation.getObjectHandles, params: [storage, 0, parent])
        var r = PTPReader(data)
        return try r.u32Array()
    }

    func objectInfo(_ handle: UInt32) throws -> MTPObject {
        var object = try MTPObject(handle: handle, objectInfo: request(PTPOperation.getObjectInfo, params: [handle]))
        if object.size == 0xFFFF_FFFF, !object.isFolder, let size = try? objectSize64(handle) {
            object.size = size
        }
        return object
    }

    func objectSize64(_ handle: UInt32) throws -> UInt64 {
        let data = try request(PTPOperation.getObjectPropValue, params: [handle, UInt32(MTPObjectProperty.objectSize)])
        var r = PTPReader(data)
        return try r.u64()
    }

    /// Contenuto di una cartella. Usa GetObjectPropList (una sola richiesta) quando il dispositivo
    /// lo consente, altrimenti GetObjectInfo per ogni elemento.
    func children(storage: UInt32, parent: UInt32, cancel: CancelToken?) throws -> [MTPObject] {
        let handles = try objectHandles(storage: storage, parent: parent)
        guard !handles.isEmpty else { return [] }
        var found: [UInt32: MTPObject] = [:]

        if deviceInfo.supports(PTPOperation.getObjectPropList), handles.count > 1 {
            let wanted = Set(handles)
            let target = parent == 0xFFFF_FFFF ? 0 : parent
            if let list = try? objectPropList(handle: target, depth: 1) {
                for object in list where wanted.contains(object.handle) {
                    found[object.handle] = object
                }
            }
        }
        var result: [MTPObject] = []
        result.reserveCapacity(handles.count)
        for handle in handles {
            if let object = found[handle], !object.name.isEmpty {
                result.append(object)
            } else {
                try cancel?.check()
                result.append(try objectInfo(handle))
            }
        }
        return result
    }

    private func objectPropList(handle: UInt32, depth: UInt32) throws -> [MTPObject] {
        let data = try request(PTPOperation.getObjectPropList, params: [handle, 0, 0xFFFF_FFFF, 0, depth])
        var r = PTPReader(data)
        let count = Int(try r.u32())
        var objects: [UInt32: MTPObject] = [:]
        var order: [UInt32] = []
        for _ in 0..<count {
            let h = try r.u32()
            let prop = try r.u16()
            let type = try r.u16()
            if objects[h] == nil {
                objects[h] = MTPObject(handle: h, storageID: 0, format: PTPObjectFormat.undefined, size: 0,
                                       parent: 0, name: "", created: nil, modified: nil)
                order.append(h)
            }
            switch prop {
            case MTPObjectProperty.objectFileName where type == 0xFFFF:
                objects[h]!.name = try r.string()
            case MTPObjectProperty.dateModified where type == 0xFFFF:
                objects[h]!.modified = MTPDate.parse(try r.string())
            case MTPObjectProperty.dateCreated where type == 0xFFFF:
                objects[h]!.created = MTPDate.parse(try r.string())
            case MTPObjectProperty.objectSize:
                if let v = try r.unsignedValue(type: type) { objects[h]!.size = v }
            case MTPObjectProperty.objectFormat:
                if let v = try r.unsignedValue(type: type) { objects[h]!.format = UInt16(truncatingIfNeeded: v) }
            case MTPObjectProperty.storageID:
                if let v = try r.unsignedValue(type: type) { objects[h]!.storageID = UInt32(truncatingIfNeeded: v) }
            case MTPObjectProperty.parentObject:
                if let v = try r.unsignedValue(type: type) { objects[h]!.parent = UInt32(truncatingIfNeeded: v) }
            default:
                try r.skipValue(type: type)
            }
        }
        return order.compactMap { objects[$0] }
    }

    /// Vero se il dispositivo permette di leggere l'oggetto a blocchi (annullamento rapido,
    /// e altre operazioni possono inserirsi tra un blocco e l'altro).
    func supportsPartialRead(size: UInt64) -> Bool {
        deviceInfo.supports(PTPOperation.getPartialObject64)
            || (deviceInfo.supports(PTPOperation.getPartialObject) && size < 0xFFFF_FFFF)
    }

    /// Legge un blocco dell'oggetto a partire da `offset`; restituisce i byte ricevuti.
    func readPartial(_ handle: UInt32, offset: UInt64, length: UInt32, cancel: CancelToken?,
                     sink: @escaping (Data) throws -> Void) throws -> UInt64 {
        var received: UInt64 = 0
        let counting: (Data) throws -> Void = { chunk in
            received += UInt64(chunk.count)
            try sink(chunk)
        }
        let response: PTPResponse
        if deviceInfo.supports(PTPOperation.getPartialObject64) {
            response = try transact(PTPOperation.getPartialObject64,
                                    params: [handle, UInt32(truncatingIfNeeded: offset),
                                             UInt32(truncatingIfNeeded: offset >> 32), length],
                                    receive: counting, cancel: cancel)
        } else {
            response = try transact(PTPOperation.getPartialObject,
                                    params: [handle, UInt32(truncatingIfNeeded: offset), length],
                                    receive: counting, cancel: cancel)
        }
        try check(response, PTPOperation.getPartialObject)
        return received
    }

    /// Legge l'oggetto intero in un'unica transazione.
    func readWhole(_ handle: UInt32, cancel: CancelToken?, sink: @escaping (Data) throws -> Void) throws {
        try check(transact(PTPOperation.getObject, params: [handle], receive: sink, cancel: cancel),
                  PTPOperation.getObject)
    }

    /// Crea un file: SendObjectInfo seguito da SendObject con il contenuto. Restituisce il nuovo handle.
    @discardableResult
    func sendObject(storage: UInt32, parent: UInt32, name: String, size: UInt64, modified: Date?,
                    source: @escaping (Int) throws -> Data) throws -> UInt32 {
        let info = MTPObject.encodeInfo(storageID: storage, parent: parent, name: name,
                                        format: PTPObjectFormat.forFileName(name), size: size, modified: modified)
        let response = try transact(PTPOperation.sendObjectInfo, params: [storage, parent],
                                    send: (UInt64(info.count), { _ in info }))
        try check(response, PTPOperation.sendObjectInfo)
        guard response.params.count >= 3 else { throw MTPError.protocolViolation("SendObjectInfo senza handle") }
        let handle = response.params[2]
        try check(transact(PTPOperation.sendObject, send: (size, source)), PTPOperation.sendObject)
        return handle
    }

    /// Crea una cartella e restituisce il suo handle.
    func createFolder(storage: UInt32, parent: UInt32, name: String) throws -> UInt32 {
        let info = MTPObject.encodeInfo(storageID: storage, parent: parent, name: name,
                                        format: PTPObjectFormat.association, size: 0, modified: Date())
        let response = try transact(PTPOperation.sendObjectInfo, params: [storage, parent],
                                    send: (UInt64(info.count), { _ in info }))
        try check(response, PTPOperation.sendObjectInfo)
        guard response.params.count >= 3 else { throw MTPError.protocolViolation("SendObjectInfo senza handle") }
        return response.params[2]
    }

    func delete(_ handle: UInt32) throws {
        try check(transact(PTPOperation.deleteObject, params: [handle, 0]), PTPOperation.deleteObject)
    }

    func rename(_ handle: UInt32, to name: String) throws {
        var w = PTPWriter()
        w.string(name)
        let data = w.data
        try check(transact(PTPOperation.setObjectPropValue, params: [handle, UInt32(MTPObjectProperty.objectFileName)],
                           send: (UInt64(data.count), { _ in data })), PTPOperation.setObjectPropValue)
    }

    // MARK: - Transazioni

    /// Esegue un'operazione che restituisce un dataset e lo restituisce intero.
    private func request(_ op: UInt16, params: [UInt32] = []) throws -> Data {
        var data = Data()
        try check(transact(op, params: params, receive: { data.append($0) }), op)
        return data
    }

    private func check(_ response: PTPResponse, _ op: UInt16) throws {
        guard response.code == PTPResponseCode.ok else { throw MTPError.response(response.code, operation: op) }
    }

    private static let headerSize = 12

    private static func header(length: UInt64, type: PTPContainerType, code: UInt16, transaction: UInt32) -> PTPWriter {
        var w = PTPWriter()
        w.u32(length > 0xFFFF_FFFF ? 0xFFFF_FFFF : UInt32(length))
        w.u16(type.rawValue)
        w.u16(code)
        w.u32(transaction)
        return w
    }

    /// Una transazione completa.
    /// - send: dimensione totale e fornitore dei blocchi (riceve il numero massimo di byte desiderati).
    /// - receive: riceve i dati della fase dati in ingresso. Se lancia un errore, i dati restanti vengono
    ///   comunque letti (per restare sincronizzati col dispositivo) e l'errore viene rilanciato alla fine.
    func transact(_ op: UInt16, params: [UInt32] = [],
                  send: (size: UInt64, source: (Int) throws -> Data)? = nil,
                  receive: ((Data) throws -> Void)? = nil,
                  cancel: CancelToken? = nil) throws -> PTPResponse {
        // OpenSession usa la transazione 0; le successive partono da 1.
        let transaction: UInt32
        if op == PTPOperation.openSession {
            transaction = 0
            transactionID = 1
        } else {
            transaction = transactionID
            transactionID &+= 1
        }

        // Fase comando
        var command = Self.header(length: UInt64(Self.headerSize + 4 * params.count), type: .command,
                                  code: op, transaction: transaction)
        for p in params { command.u32(p) }
        try transport.write(command.data, timeout: timeout)

        // Fase dati in uscita
        if let send {
            let total = UInt64(Self.headerSize) + send.size
            let header = Self.header(length: total, type: .data, code: op, transaction: transaction).data
            let blockSize = 1 << 20
            var sentPayload: UInt64 = 0
            var first = true
            while first || sentPayload < send.size {
                var block = first ? header : Data()
                let room = blockSize - block.count
                let wanted = Int(min(UInt64(room), send.size - sentPayload))
                if wanted > 0 {
                    let chunk = try send.source(wanted)
                    guard !chunk.isEmpty else { throw MTPError.protocolViolation("file locale più corto del previsto") }
                    block.append(chunk)
                    sentPayload += UInt64(chunk.count)
                }
                try transport.write(block, timeout: max(timeout, 60))
                first = false
            }
            // Se la fase dati termina esattamente a fine pacchetto serve un pacchetto vuoto.
            if total % UInt64(transport.maxPacketSizeOut) == 0 {
                try transport.write(Data(), timeout: timeout)
            }
        }

        // Fase dati in ingresso e risposta
        var deferredError: Error?
        while true {
            var packet = try transport.read(maxLength: USBTransport.readBufferSize, timeout: timeout)
            if packet.isEmpty {
                // Pacchetto di lunghezza zero rimasto dalla fase precedente.
                packet = try transport.read(maxLength: USBTransport.readBufferSize, timeout: timeout)
            }
            guard packet.count >= Self.headerSize else {
                throw MTPError.protocolViolation("contenitore di \(packet.count) byte")
            }
            var r = PTPReader(packet)
            let length = try r.u32()
            let rawType = try r.u16()
            let code = try r.u16()
            let responseTID = try r.u32()
            guard let type = PTPContainerType(rawValue: rawType) else {
                throw MTPError.protocolViolation("tipo di contenitore \(rawType)")
            }

            switch type {
            case .data:
                var payload = packet.subdata(in: Self.headerSize..<packet.count)
                deliver(&payload, to: receive, error: &deferredError, cancel: cancel)
                if length == 0xFFFF_FFFF {
                    // Lunghezza sconosciuta (> 4 GB): leggi fino a un trasferimento corto.
                    var last = packet.count
                    while last == USBTransport.readBufferSize {
                        var chunk = try transport.read(maxLength: USBTransport.readBufferSize, timeout: max(timeout, 60))
                        last = chunk.count
                        deliver(&chunk, to: receive, error: &deferredError, cancel: cancel)
                    }
                } else {
                    var remaining = Int(length) - packet.count
                    while remaining > 0 {
                        var chunk = try transport.read(maxLength: min(remaining, USBTransport.readBufferSize),
                                                       timeout: max(timeout, 60))
                        if chunk.isEmpty { throw MTPError.protocolViolation("fase dati interrotta") }
                        remaining -= chunk.count
                        deliver(&chunk, to: receive, error: &deferredError, cancel: cancel)
                    }
                }
            case .response:
                guard responseTID == transaction || op == PTPOperation.openSession else {
                    throw MTPError.protocolViolation("risposta alla transazione \(responseTID) invece di \(transaction)")
                }
                var params: [UInt32] = []
                let count = min(5, (Int(length) - Self.headerSize) / 4)
                for _ in 0..<max(0, count) {
                    if let p = try? r.u32() { params.append(p) }
                }
                if let deferredError { throw deferredError }
                return PTPResponse(code: code, params: params)
            case .command, .event:
                // Non dovrebbero arrivare sull'endpoint bulk: ignora e continua.
                continue
            }
        }
    }

    private func deliver(_ data: inout Data, to receive: ((Data) throws -> Void)?, error: inout Error?,
                         cancel: CancelToken?) {
        guard error == nil, !data.isEmpty, let receive else { return }
        if cancel?.isCancelled == true {
            error = CancellationError()
            return
        }
        do {
            try receive(data)
        } catch let e {
            error = e
        }
    }
}
