import Foundation
import IOKit
import IOUSBHost

/// Canale a pacchetti verso il dispositivo: astratto per poterlo simulare nei test.
protocol MTPTransport: AnyObject {
    /// Dimensione massima dei pacchetti dell'endpoint bulk OUT (serve per il pacchetto di lunghezza zero).
    var maxPacketSizeOut: Int { get }
    /// Dimensione massima dei pacchetti dell'endpoint bulk IN.
    var maxPacketSizeIn: Int { get }
    func write(_ data: Data, timeout: TimeInterval) throws
    /// Legge al massimo `maxLength` byte (un trasferimento USB: termina con un pacchetto corto).
    func read(maxLength: Int, timeout: TimeInterval) throws -> Data
    func close()
}

/// Errori di basso livello del collegamento USB.
struct USBError: LocalizedError {
    enum Kind {
        case busy, notFound, noEndpoints, io(Int32), disconnected
    }
    let kind: Kind

    static let kIOReturnExclusiveAccess = Int32(bitPattern: 0xE00002C5)
    static let kIOReturnNoDevice = Int32(bitPattern: 0xE00002C0)
    static let kIOReturnNotResponding = Int32(bitPattern: 0xE00002ED)
    static let kIOReturnAborted = Int32(bitPattern: 0xE00002EB)
    static let kIOReturnTimeout = Int32(bitPattern: 0xE00002D6)
    static let kIOReturnOffline = Int32(bitPattern: 0xE00002E3)

    var isBusy: Bool { if case .busy = kind { return true }; return false }

    var errorDescription: String? {
        switch kind {
        case .busy:
            return String(localized: "Il telefono è già in uso da un'altra app (per esempio Acquisizione Immagine, Foto o Android File Transfer).")
        case .notFound, .disconnected:
            return String(localized: "Il telefono è stato scollegato.")
        case .noEndpoints:
            return String(localized: "Il dispositivo non espone un'interfaccia MTP utilizzabile.")
        case .io(let code):
            if code == Self.kIOReturnTimeout {
                return String(localized: "Il telefono non risponde (tempo scaduto). Controlla che sia sbloccato.")
            }
            return String(localized: "Errore USB 0x\(String(UInt32(bitPattern: code), radix: 16, uppercase: true)).")
        }
    }

    static func from(_ error: Error) -> USBError {
        let code = Int32(truncatingIfNeeded: (error as NSError).code)
        switch code {
        case kIOReturnExclusiveAccess: return USBError(kind: .busy)
        case kIOReturnNoDevice, kIOReturnNotResponding, kIOReturnOffline: return USBError(kind: .disconnected)
        default: return USBError(kind: .io(code))
        }
    }
}

/// Collegamento reale tramite IOUSBHost: endpoint bulk IN/OUT dell'interfaccia MTP.
final class USBTransport: MTPTransport {
    private let interface: IOUSBHostInterface
    private let bulkIn: IOUSBHostPipe
    private let bulkOut: IOUSBHostPipe
    private let readBuffer: NSMutableData
    let maxPacketSizeIn: Int
    let maxPacketSizeOut: Int
    private var closed = false

    /// Dimensione del buffer di lettura: multiplo di ogni dimensione di pacchetto USB.
    static let readBufferSize = 1 << 20

    init(service: io_service_t, queue: DispatchQueue) throws {
        do {
            interface = try IOUSBHostInterface(__ioService: service, options: [], queue: queue, interestHandler: nil)
        } catch {
            throw USBError.from(error)
        }

        let config = interface.configurationDescriptor
        let ifaceDesc = interface.interfaceDescriptor
        var inAddress: Int?
        var outAddress: Int?
        var inPacket = 512
        var outPacket = 512
        var current: UnsafePointer<IOUSBDescriptorHeader>? = nil
        while let endpoint = IOUSBGetNextEndpointDescriptor(config, ifaceDesc, current) {
            let address = Int(endpoint.pointee.bEndpointAddress)
            let type = endpoint.pointee.bmAttributes & 0x03
            let packet = Int(UInt16(littleEndian: endpoint.pointee.wMaxPacketSize) & 0x07FF)
            if type == 0x02 {   // bulk
                if address & 0x80 != 0 {
                    if inAddress == nil { inAddress = address; inPacket = max(packet, 8) }
                } else if outAddress == nil {
                    outAddress = address
                    outPacket = max(packet, 8)
                }
            }
            current = UnsafeRawPointer(endpoint).assumingMemoryBound(to: IOUSBDescriptorHeader.self)
        }
        guard let inAddress, let outAddress else {
            interface.destroy()
            throw USBError(kind: .noEndpoints)
        }
        do {
            bulkIn = try interface.copyPipe(withAddress: inAddress)
            bulkOut = try interface.copyPipe(withAddress: outAddress)
            readBuffer = try interface.ioData(withCapacity: Self.readBufferSize)
        } catch {
            interface.destroy()
            throw USBError.from(error)
        }
        maxPacketSizeIn = inPacket
        maxPacketSizeOut = outPacket
    }

    deinit { close() }

    /// Stringa descrittiva dell'interfaccia (per le interfacce MTP "vendor specific" vale "MTP").
    static func interfaceString(service: io_service_t) -> String? {
        guard let iface = try? IOUSBHostInterface(__ioService: service, options: [], queue: nil, interestHandler: nil) else {
            return nil
        }
        defer { iface.destroy() }
        let index = Int(iface.interfaceDescriptor.pointee.iInterface)
        guard index != 0 else { return nil }
        return (try? iface.__string(with: index, languageID: 0x0409)) as String?
    }

    func write(_ data: Data, timeout: TimeInterval) throws {
        guard !closed else { throw USBError(kind: .disconnected) }
        let buffer = NSMutableData(data: data)
        var transferred = 0
        do {
            try bulkOut.__sendIORequest(with: buffer, bytesTransferred: &transferred, completionTimeout: timeout)
        } catch {
            throw USBError.from(error)
        }
        guard transferred == data.count else { throw USBError(kind: .io(USBError.kIOReturnAborted)) }
    }

    func read(maxLength: Int, timeout: TimeInterval) throws -> Data {
        guard !closed else { throw USBError(kind: .disconnected) }
        // La lunghezza richiesta deve essere un multiplo della dimensione dei pacchetti.
        var length = min(maxLength, Self.readBufferSize)
        length = max(maxPacketSizeIn, (length + maxPacketSizeIn - 1) / maxPacketSizeIn * maxPacketSizeIn)
        let request: NSMutableData
        if length == Self.readBufferSize {
            request = readBuffer
        } else {
            request = NSMutableData(length: length)!
        }
        var transferred = 0
        do {
            try bulkIn.__sendIORequest(with: request, bytesTransferred: &transferred, completionTimeout: timeout)
        } catch {
            throw USBError.from(error)
        }
        return Data(bytes: request.bytes, count: transferred)
    }

    func close() {
        guard !closed else { return }
        closed = true
        try? bulkIn.__abort(with: .synchronous)
        try? bulkOut.__abort(with: .synchronous)
        interface.destroy()
    }
}
