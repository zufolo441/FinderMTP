import Foundation
import IOKit
import IOKit.usb

/// Un telefono (o altro dispositivo MTP) collegato via USB.
struct MTPDeviceRef: Identifiable, Hashable, Sendable {
    /// ID della voce di registro IOKit dell'interfaccia MTP.
    let id: UInt64
    let vendor: String
    let product: String
    let serial: String
    let vendorID: Int
    let productID: Int

    var displayName: String {
        let p = product.trimmingCharacters(in: .whitespaces)
        let v = vendor.trimmingCharacters(in: .whitespaces)
        if p.isEmpty { return v.isEmpty ? String(localized: "Dispositivo Android") : v }
        if v.isEmpty || p.localizedCaseInsensitiveContains(v) { return p }
        return "\(v) \(p)"
    }

    /// Chiave stabile del telefono (per ricordare i preferiti tra un collegamento e l'altro).
    var persistentKey: String {
        serial.isEmpty ? String(format: "%04x:%04x", vendorID, productID) : serial
    }

    /// Servizio IOKit dell'interfaccia (da rilasciare con IOObjectRelease), se ancora collegata.
    func copyService() -> io_service_t? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IORegistryEntryIDMatching(id))
        return service == IO_OBJECT_NULL ? nil : service
    }
}

/// Rileva il collegamento e lo scollegamento dei dispositivi MTP.
@MainActor
final class DeviceMonitor: ObservableObject {
    static let shared = DeviceMonitor()

    @Published private(set) var devices: [MTPDeviceRef] = []

    private var port: IONotificationPortRef?
    private var addedIterator: io_iterator_t = 0
    private var removedIterator: io_iterator_t = 0
    /// Interfacce "vendor specific" già esaminate (per non riaprirle a ogni scansione).
    private var rejected = Set<UInt64>()

    private init() {}

    func start() {
        guard port == nil, let port = IONotificationPortCreate(kIOMainPortDefault) else { return }
        self.port = port
        IONotificationPortSetDispatchQueue(port, DispatchQueue.main)
        let context = Unmanaged.passUnretained(self).toOpaque()

        let added: IOServiceMatchingCallback = { refcon, iterator in
            guard let refcon else { return }
            let monitor = Unmanaged<DeviceMonitor>.fromOpaque(refcon).takeUnretainedValue()
            MainActor.assumeIsolated { monitor.handleAdded(iterator) }
        }
        let removed: IOServiceMatchingCallback = { refcon, iterator in
            guard let refcon else { return }
            let monitor = Unmanaged<DeviceMonitor>.fromOpaque(refcon).takeUnretainedValue()
            MainActor.assumeIsolated { monitor.handleRemoved(iterator) }
        }
        IOServiceAddMatchingNotification(port, kIOFirstMatchNotification, IOServiceMatching("IOUSBHostInterface"),
                                         added, context, &addedIterator)
        handleAdded(addedIterator)
        IOServiceAddMatchingNotification(port, kIOTerminatedNotification, IOServiceMatching("IOUSBHostInterface"),
                                         removed, context, &removedIterator)
        handleRemoved(removedIterator)
    }

    /// Riesamina i dispositivi già collegati (per esempio dopo aver scelto "Trasferimento file").
    func rescan() {
        rejected.removeAll()
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOUSBHostInterface"), &iterator) == KERN_SUCCESS else {
            return
        }
        handleAdded(iterator)
        IOObjectRelease(iterator)
    }

    private func handleAdded(_ iterator: io_iterator_t) {
        while case let service = IOIteratorNext(iterator), service != IO_OBJECT_NULL {
            defer { IOObjectRelease(service) }
            var entryID: UInt64 = 0
            IORegistryEntryGetRegistryEntryID(service, &entryID)
            guard !devices.contains(where: { $0.id == entryID }), !rejected.contains(entryID) else { continue }
            if let device = Self.describe(service, entryID: entryID) {
                devices.append(device)
            } else {
                rejected.insert(entryID)
            }
        }
    }

    private func handleRemoved(_ iterator: io_iterator_t) {
        while case let service = IOIteratorNext(iterator), service != IO_OBJECT_NULL {
            var entryID: UInt64 = 0
            IORegistryEntryGetRegistryEntryID(service, &entryID)
            IOObjectRelease(service)
            devices.removeAll { $0.id == entryID }
            rejected.remove(entryID)
        }
    }

    // MARK: - Riconoscimento delle interfacce MTP

    private static func intProperty(_ service: io_service_t, _ key: String, parents: Bool = false) -> Int? {
        let options = parents ? IOOptionBits(kIORegistryIterateRecursively | kIORegistryIterateParents) : 0
        let value = IORegistryEntrySearchCFProperty(service, kIOServicePlane, key as CFString, kCFAllocatorDefault, options)
        return (value as? NSNumber)?.intValue
    }

    private static func stringProperty(_ service: io_service_t, _ keys: [String], parents: Bool) -> String? {
        let options = parents ? IOOptionBits(kIORegistryIterateRecursively | kIORegistryIterateParents) : 0
        for key in keys {
            if let value = IORegistryEntrySearchCFProperty(service, kIOServicePlane, key as CFString,
                                                           kCFAllocatorDefault, options) as? String,
               !value.isEmpty {
                return value
            }
        }
        return nil
    }

    /// Restituisce il dispositivo se l'interfaccia è MTP:
    /// - classe 6/1/1 (Still Image, come le fotocamere PTP e molti telefoni), oppure
    /// - classe 255/255/0 con descrizione "MTP" (l'interfaccia MTP di Android).
    /// L'interfaccia ADB (255/66/1) viene sempre ignorata.
    private static func describe(_ service: io_service_t, entryID: UInt64) -> MTPDeviceRef? {
        guard let cls = intProperty(service, "bInterfaceClass"),
              let sub = intProperty(service, "bInterfaceSubClass"),
              let proto = intProperty(service, "bInterfaceProtocol") else { return nil }

        let isStillImage = cls == 6 && sub == 1 && proto == 1
        let isVendorMTP: Bool
        if cls == 0xFF && sub == 0xFF && proto == 0 {
            let name = stringProperty(service, ["kUSBString", "USB Interface Name"], parents: false)
                ?? USBTransport.interfaceString(service: service)
            isVendorMTP = name?.uppercased().contains("MTP") == true
        } else {
            isVendorMTP = false
        }
        guard isStillImage || isVendorMTP else { return nil }

        return MTPDeviceRef(
            id: entryID,
            vendor: stringProperty(service, ["kUSBVendorString", "USB Vendor Name"], parents: true) ?? "",
            product: stringProperty(service, ["kUSBProductString", "USB Product Name"], parents: true) ?? "",
            serial: stringProperty(service, ["kUSBSerialNumberString", "USB Serial Number"], parents: true) ?? "",
            vendorID: intProperty(service, "idVendor", parents: true) ?? 0,
            productID: intProperty(service, "idProduct", parents: true) ?? 0
        )
    }
}
