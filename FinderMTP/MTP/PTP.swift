import Foundation

// Costanti e strutture dati del protocollo PTP/MTP (USB Still Image Class + estensioni MTP/Android).

enum PTPContainerType: UInt16 {
    case command = 1, data = 2, response = 3, event = 4
}

enum PTPOperation {
    static let getDeviceInfo: UInt16 = 0x1001
    static let openSession: UInt16 = 0x1002
    static let closeSession: UInt16 = 0x1003
    static let getStorageIDs: UInt16 = 0x1004
    static let getStorageInfo: UInt16 = 0x1005
    static let getObjectHandles: UInt16 = 0x1007
    static let getObjectInfo: UInt16 = 0x1008
    static let getObject: UInt16 = 0x1009
    static let getThumb: UInt16 = 0x100A
    static let deleteObject: UInt16 = 0x100B
    static let sendObjectInfo: UInt16 = 0x100C
    static let sendObject: UInt16 = 0x100D
    static let moveObject: UInt16 = 0x1019
    static let getPartialObject: UInt16 = 0x101B
    static let getObjectPropValue: UInt16 = 0x9803
    static let setObjectPropValue: UInt16 = 0x9804
    static let getObjectPropList: UInt16 = 0x9805
    /// Estensione Android: lettura parziale con offset a 64 bit.
    static let getPartialObject64: UInt16 = 0x95C1
}

enum PTPResponseCode {
    static let ok: UInt16 = 0x2001
    static let sessionAlreadyOpen: UInt16 = 0x201E
}

enum MTPObjectProperty {
    static let storageID: UInt16 = 0xDC01
    static let objectFormat: UInt16 = 0xDC02
    static let objectSize: UInt16 = 0xDC04
    static let objectFileName: UInt16 = 0xDC07
    static let dateCreated: UInt16 = 0xDC08
    static let dateModified: UInt16 = 0xDC09
    static let parentObject: UInt16 = 0xDC0B
}

enum PTPObjectFormat {
    static let undefined: UInt16 = 0x3000
    static let association: UInt16 = 0x3001
    static let text: UInt16 = 0x3004
    static let html: UInt16 = 0x3005
    static let mp3: UInt16 = 0x3009
    static let avi: UInt16 = 0x300A
    static let mpeg: UInt16 = 0x300B
    static let jpeg: UInt16 = 0x3801
    static let gif: UInt16 = 0x3807
    static let png: UInt16 = 0x380B
    static let tiff: UInt16 = 0x380D
    static let mp4: UInt16 = 0xB982
    static let aac: UInt16 = 0xB903
    static let ogg: UInt16 = 0xB902
    static let flac: UInt16 = 0xB906

    /// Formato MTP da dichiarare quando si carica un file (serve ad Android per il catalogo multimediale).
    static func forFileName(_ name: String) -> UInt16 {
        switch (name as NSString).pathExtension.lowercased() {
        case "jpg", "jpeg": return jpeg
        case "png": return png
        case "gif": return gif
        case "tif", "tiff": return tiff
        case "mp3": return mp3
        case "aac", "m4a": return aac
        case "ogg", "oga": return ogg
        case "flac": return flac
        case "mp4", "m4v", "mov", "3gp": return mp4
        case "avi": return avi
        case "mpg", "mpeg": return mpeg
        case "txt": return text
        case "htm", "html": return html
        default: return undefined
        }
    }
}

/// Errore restituito dal dispositivo o dal protocollo.
struct MTPError: LocalizedError {
    enum Kind {
        case response(UInt16)
        case protocolViolation(String)
        case notConnected
        case noStorage
    }

    let kind: Kind
    var operation: UInt16 = 0

    static func response(_ code: UInt16, operation: UInt16) -> MTPError {
        MTPError(kind: .response(code), operation: operation)
    }
    static func protocolViolation(_ message: String) -> MTPError {
        MTPError(kind: .protocolViolation(message))
    }

    var responseCode: UInt16? {
        if case .response(let code) = kind { return code }
        return nil
    }

    var errorDescription: String? {
        switch kind {
        case .response(let code):
            return Self.describe(code)
        case .protocolViolation(let message):
            return String(localized: "Risposta non valida dal dispositivo (\(message)).")
        case .notConnected:
            return String(localized: "Il dispositivo non è collegato.")
        case .noStorage:
            return String(localized: "Il telefono non mostra nessuna memoria. Sbloccalo e scegli “Trasferimento file” nella notifica USB.")
        }
    }

    static func describe(_ code: UInt16) -> String {
        switch code {
        case 0x2002: return String(localized: "Errore generico del dispositivo.")
        case 0x2003: return String(localized: "Sessione MTP non aperta.")
        case 0x2005: return String(localized: "Operazione non supportata dal dispositivo.")
        case 0x2008: return String(localized: "Memoria non valida.")
        case 0x2009: return String(localized: "L'elemento non esiste più sul dispositivo.")
        case 0x200C: return String(localized: "La memoria del dispositivo è piena.")
        case 0x200D: return String(localized: "L'elemento è protetto da scrittura.")
        case 0x200E: return String(localized: "La memoria è di sola lettura.")
        case 0x200F: return String(localized: "Accesso negato dal dispositivo.")
        case 0x2013: return String(localized: "La memoria non è disponibile (telefono bloccato?).")
        case 0x2019: return String(localized: "Il dispositivo è occupato, riprova tra poco.")
        case 0x201A: return String(localized: "Oggetto padre non valido.")
        case 0x201D: return String(localized: "Parametro non valido.")
        case 0x201F: return String(localized: "Operazione annullata dal dispositivo.")
        case 0xA80A: return String(localized: "Il dispositivo non accetta questo nome.")
        default: return String(localized: "Il dispositivo ha risposto con l'errore 0x\(String(code, radix: 16, uppercase: true)).")
        }
    }
}

// MARK: - Lettura e scrittura dei dataset (little endian)

struct PTPWriter {
    private(set) var data = Data()

    mutating func u8(_ v: UInt8) { data.append(v) }
    mutating func u16(_ v: UInt16) { withUnsafeBytes(of: v.littleEndian) { data.append(contentsOf: $0) } }
    mutating func u32(_ v: UInt32) { withUnsafeBytes(of: v.littleEndian) { data.append(contentsOf: $0) } }
    mutating func u64(_ v: UInt64) { withUnsafeBytes(of: v.littleEndian) { data.append(contentsOf: $0) } }

    /// Stringa PTP: numero di caratteri UTF-16 (terminatore incluso), poi i caratteri.
    mutating func string(_ s: String) {
        let units = Array(s.utf16.prefix(254))
        if units.isEmpty {
            u8(0)
            return
        }
        u8(UInt8(units.count + 1))
        for unit in units { u16(unit) }
        u16(0)
    }
}

struct PTPReader {
    let data: Data
    private(set) var offset: Int

    init(_ data: Data, offset: Int = 0) {
        self.data = data
        self.offset = offset
    }

    var remaining: Int { data.count - offset }

    private mutating func bytes(_ n: Int) throws -> Data {
        guard n >= 0, remaining >= n else { throw MTPError.protocolViolation("dataset troncato") }
        let start = data.startIndex + offset
        offset += n
        return data[start..<start + n]
    }

    private mutating func integer<T: FixedWidthInteger>(_: T.Type) throws -> T {
        let chunk = try bytes(MemoryLayout<T>.size)
        var value: T = 0
        for (i, byte) in chunk.enumerated() {
            value |= T(byte) << (8 * i)
        }
        return value
    }

    mutating func u8() throws -> UInt8 { try integer(UInt8.self) }
    mutating func u16() throws -> UInt16 { try integer(UInt16.self) }
    mutating func u32() throws -> UInt32 { try integer(UInt32.self) }
    mutating func u64() throws -> UInt64 { try integer(UInt64.self) }

    mutating func skip(_ n: Int) throws { _ = try bytes(n) }

    mutating func string() throws -> String {
        let count = Int(try u8())
        guard count > 0 else { return "" }
        var units: [UInt16] = []
        units.reserveCapacity(count)
        for _ in 0..<count { units.append(try u16()) }
        if let end = units.firstIndex(of: 0) { units.removeSubrange(end...) }
        return String(decoding: units, as: UTF16.self)
    }

    mutating func u16Array() throws -> [UInt16] {
        let count = Int(try u32())
        guard count <= remaining / 2 else { throw MTPError.protocolViolation("array troppo lungo") }
        return try (0..<count).map { _ in try u16() }
    }

    mutating func u32Array() throws -> [UInt32] {
        let count = Int(try u32())
        guard count <= remaining / 4 else { throw MTPError.protocolViolation("array troppo lungo") }
        return try (0..<count).map { _ in try u32() }
    }

    /// Salta un valore del tipo dati PTP indicato (usato per le proprietà che non interessano).
    mutating func skipValue(type: UInt16) throws {
        switch type {
        case 0x0001, 0x0002: try skip(1)
        case 0x0003, 0x0004: try skip(2)
        case 0x0005, 0x0006: try skip(4)
        case 0x0007, 0x0008: try skip(8)
        case 0x0009, 0x000A: try skip(16)
        case 0xFFFF: _ = try string()
        case 0x4001...0x400A:
            let count = Int(try u32())
            let size: Int
            switch type & 0xFF {
            case 1, 2: size = 1
            case 3, 4: size = 2
            case 5, 6: size = 4
            case 7, 8: size = 8
            default: size = 16
            }
            guard count <= remaining / size else { throw MTPError.protocolViolation("array troppo lungo") }
            try skip(count * size)
        default:
            throw MTPError.protocolViolation("tipo dati 0x\(String(type, radix: 16)) sconosciuto")
        }
    }

    /// Legge un valore intero di qualunque ampiezza come UInt64.
    mutating func unsignedValue(type: UInt16) throws -> UInt64? {
        switch type {
        case 0x0001, 0x0002: return UInt64(try u8())
        case 0x0003, 0x0004: return UInt64(try u16())
        case 0x0005, 0x0006: return UInt64(try u32())
        case 0x0007, 0x0008: return try u64()
        default:
            try skipValue(type: type)
            return nil
        }
    }
}

// MARK: - Dataset

struct MTPDeviceInfo: Sendable {
    var vendorExtension = ""
    var operations: Set<UInt16> = []
    var manufacturer = ""
    var model = ""
    var deviceVersion = ""
    var serialNumber = ""

    init() {}

    init(_ data: Data) throws {
        var r = PTPReader(data)
        _ = try r.u16()          // StandardVersion
        _ = try r.u32()          // VendorExtensionID
        _ = try r.u16()          // VendorExtensionVersion
        vendorExtension = try r.string()
        _ = try r.u16()          // FunctionalMode
        operations = Set(try r.u16Array())
        _ = try r.u16Array()     // EventsSupported
        _ = try r.u16Array()     // DevicePropertiesSupported
        _ = try r.u16Array()     // CaptureFormats
        _ = try r.u16Array()     // PlaybackFormats
        manufacturer = try r.string()
        model = try r.string()
        deviceVersion = try r.string()
        serialNumber = (try? r.string()) ?? ""
    }

    func supports(_ op: UInt16) -> Bool { operations.contains(op) }
}

struct MTPStorageInfo: Sendable, Hashable {
    var id: UInt32
    var storageType: UInt16
    var accessCapability: UInt16
    var capacity: UInt64
    var freeSpace: UInt64
    var description: String
    var volumeLabel: String

    init(id: UInt32, data: Data) throws {
        var r = PTPReader(data)
        self.id = id
        storageType = try r.u16()
        _ = try r.u16()          // FilesystemType
        accessCapability = try r.u16()
        capacity = try r.u64()
        freeSpace = try r.u64()
        _ = try r.u32()          // FreeSpaceInObjects
        description = try r.string()
        volumeLabel = (try? r.string()) ?? ""
    }

    var isReadOnly: Bool { accessCapability != 0 }
    /// 0x0003 = memoria fissa, 0x0004 = rimovibile (scheda SD).
    var isRemovable: Bool { storageType == 0x0002 || storageType == 0x0004 }

    var displayName: String {
        let d = description.trimmingCharacters(in: .whitespaces)
        if !d.isEmpty { return d }
        let v = volumeLabel.trimmingCharacters(in: .whitespaces)
        if !v.isEmpty { return v }
        return isRemovable ? String(localized: "Scheda SD") : String(localized: "Memoria interna")
    }
}

/// Le informazioni di un oggetto (file o cartella) sul dispositivo.
struct MTPObject: Sendable {
    var handle: UInt32
    var storageID: UInt32
    var format: UInt16
    var size: UInt64
    var parent: UInt32
    var name: String
    var created: Date?
    var modified: Date?

    var isFolder: Bool { format == PTPObjectFormat.association }

    init(handle: UInt32, storageID: UInt32, format: UInt16, size: UInt64, parent: UInt32,
         name: String, created: Date?, modified: Date?) {
        self.handle = handle
        self.storageID = storageID
        self.format = format
        self.size = size
        self.parent = parent
        self.name = name
        self.created = created
        self.modified = modified
    }

    /// Decodifica il dataset ObjectInfo (risposta a GetObjectInfo).
    init(handle: UInt32, objectInfo data: Data) throws {
        var r = PTPReader(data)
        self.handle = handle
        storageID = try r.u32()
        format = try r.u16()
        _ = try r.u16()                  // ProtectionStatus
        size = UInt64(try r.u32())       // 0xFFFFFFFF se > 4 GB
        _ = try r.u16()                  // ThumbFormat
        _ = try r.u32()                  // ThumbCompressedSize
        _ = try r.u32()                  // ThumbPixWidth
        _ = try r.u32()                  // ThumbPixHeight
        _ = try r.u32()                  // ImagePixWidth
        _ = try r.u32()                  // ImagePixHeight
        _ = try r.u32()                  // ImageBitDepth
        parent = try r.u32()
        let associationType = try r.u16()
        _ = try r.u32()                  // AssociationDesc
        _ = try r.u32()                  // SequenceNumber
        name = try r.string()
        created = MTPDate.parse(try r.string())
        modified = MTPDate.parse((try? r.string()) ?? "")
        if format == PTPObjectFormat.undefined && associationType == 0x0001 {
            format = PTPObjectFormat.association
        }
    }

    /// Codifica il dataset ObjectInfo per SendObjectInfo.
    static func encodeInfo(storageID: UInt32, parent: UInt32, name: String, format: UInt16,
                           size: UInt64, modified: Date?) -> Data {
        var w = PTPWriter()
        w.u32(storageID)
        w.u16(format)
        w.u16(0)                                     // ProtectionStatus
        w.u32(size >= 0xFFFF_FFFF ? 0xFFFF_FFFF : UInt32(size))
        w.u16(0); w.u32(0); w.u32(0); w.u32(0)       // Thumb*
        w.u32(0); w.u32(0); w.u32(0)                 // Image*
        w.u32(parent)
        w.u16(format == PTPObjectFormat.association ? 0x0001 : 0)  // AssociationType
        w.u32(0)                                     // AssociationDesc
        w.u32(0)                                     // SequenceNumber
        w.string(name)
        w.string("")                                 // DateCreated
        w.string(modified.map(MTPDate.format) ?? "") // DateModified
        w.string("")                                 // Keywords
        return w.data
    }
}

/// Date MTP: "YYYYMMDDThhmmss[.s][Z|±hhmm]". Senza fuso orario sono nell'ora locale del telefono.
enum MTPDate {
    static func parse(_ string: String) -> Date? {
        let s = string.trimmingCharacters(in: .whitespaces)
        guard s.count >= 15 else { return nil }
        let chars = Array(s)
        func num(_ from: Int, _ len: Int) -> Int? {
            guard from + len <= chars.count else { return nil }
            return Int(String(chars[from..<from + len]))
        }
        guard chars[8] == "T",
              let year = num(0, 4), let month = num(4, 2), let day = num(6, 2),
              let hour = num(9, 2), let minute = num(11, 2), let second = num(13, 2),
              year > 1970 else { return nil }

        var timeZone = TimeZone.current
        var rest = String(chars[15...])
        if rest.hasPrefix(".") {
            rest = String(rest.drop { $0 == "." || $0.isNumber })
        }
        if rest.hasPrefix("Z") {
            timeZone = TimeZone(secondsFromGMT: 0)!
        } else if let sign = rest.first, sign == "+" || sign == "-" {
            let digits = rest.dropFirst().filter(\.isNumber)
            if digits.count >= 4, let hh = Int(digits.prefix(2)), let mm = Int(digits.dropFirst(2).prefix(2)) {
                let offset = (hh * 3600 + mm * 60) * (sign == "-" ? -1 : 1)
                timeZone = TimeZone(secondsFromGMT: offset) ?? timeZone
            }
        }
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        components.hour = hour
        components.minute = minute
        components.second = second
        components.timeZone = timeZone
        return Calendar(identifier: .gregorian).date(from: components)
    }

    static func format(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = .current
        f.dateFormat = "yyyyMMdd'T'HHmmss"
        return f.string(from: date)
    }
}
