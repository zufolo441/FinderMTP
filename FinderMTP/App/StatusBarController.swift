import AppKit
import Quartz
import SwiftUI
import Combine

/// Apre nuove finestre del browser anche da codice AppKit (menu nella barra di stato).
@MainActor
final class WindowOpener {
    static let shared = WindowOpener()

    /// Azione `openWindow` presa dall'ambiente SwiftUI della prima finestra.
    var action: OpenWindowAction?
    /// Telefono da aprire nella prossima finestra creata.
    private var pending: MTPDeviceRef?

    func open(_ device: MTPDeviceRef) {
        pending = device
        NSApp.activate()
        action?(id: "browser")
    }

    func takePending() -> MTPDeviceRef? {
        defer { pending = nil }
        return pending
    }
}

/// Icona nella barra di stato con l'elenco dei telefoni collegati.
@MainActor
final class StatusBarController: NSObject, NSMenuDelegate {
    static let shared = StatusBarController()

    private var item: NSStatusItem?
    private var cancellables = Set<AnyCancellable>()
    private let monitor = DeviceMonitor.shared
    private let center = StatusCenter.shared

    func start() {
        guard item == nil else { return }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.imagePosition = .imageOnly
        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        item.menu = menu
        self.item = item

        monitor.$devices
            .combineLatest(center.$statuses)
            .receive(on: RunLoop.main)
            .sink { [weak self] devices, _ in
                self?.center.prune(keeping: devices)
                self?.update(devices)
            }
            .store(in: &cancellables)
        update(monitor.devices)
    }

    private func update(_ devices: [MTPDeviceRef]) {
        let state = center.overallState(devices: devices)
        item?.button?.image = StatusIcon.image(for: state)
        let tip: String
        switch state {
        case .idle: tip = String(localized: "Finder MTP – nessun telefono collegato")
        case .connected:
            tip = devices.count == 1
                ? String(localized: "Finder MTP – 1 telefono collegato")
                : String(localized: "Finder MTP – \(devices.count) telefoni collegati")
        case .warning: tip = String(localized: "Finder MTP – un telefono richiede attenzione")
        case .error: tip = String(localized: "Finder MTP – errore di collegamento")
        }
        item?.button?.toolTip = tip
    }

    // MARK: - Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let devices = monitor.devices

        let header = NSMenuItem(title: devices.isEmpty ? String(localized: "Nessun telefono collegato")
                                                       : String(localized: "Telefoni collegati"),
                                action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)

        if devices.isEmpty {
            let hint = NSMenuItem(title: String(localized: "Collega il telefono e scegli “Trasferimento file”"),
                                  action: nil, keyEquivalent: "")
            hint.isEnabled = false
            menu.addItem(hint)
        }

        for device in devices {
            let status = center.status(of: device.id)
            let entry = NSMenuItem(title: name(of: device), action: #selector(openDevice(_:)), keyEquivalent: "")
            entry.target = self
            entry.representedObject = device.id
            entry.image = Self.dot(for: status)
            if #available(macOS 14.4, *) {
                entry.subtitle = Self.describe(status)
            } else {
                // Prima di macOS 14.4 le voci di menu non hanno il sottotitolo: lo stato va nel titolo.
                entry.title = "\(name(of: device)) – \(Self.describe(status))"
            }
            entry.toolTip = String(localized: "Apri “\(device.displayName)” in Finder MTP")
            if status == .open { entry.state = .on }
            menu.addItem(entry)
        }

        menu.addItem(.separator())
        let newWindow = NSMenuItem(title: String(localized: "Nuova finestra"), action: #selector(openNewWindow), keyEquivalent: "")
        newWindow.target = self
        menu.addItem(newWindow)
        let rescan = NSMenuItem(title: String(localized: "Cerca di nuovo i telefoni"), action: #selector(rescanDevices), keyEquivalent: "")
        rescan.target = self
        menu.addItem(rescan)
        let help = NSMenuItem(title: String(localized: "Guida di Finder MTP"), action: #selector(openGuide), keyEquivalent: "")
        help.target = self
        menu.addItem(help)
        menu.addItem(.separator())
        let quit = NSMenuItem(title: String(localized: "Esci da Finder MTP"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        quit.target = NSApp
        menu.addItem(quit)
    }

    /// Nome del telefono: il modello letto via MTP se la finestra l'ha aperto, altrimenti quello USB.
    private func name(of device: MTPDeviceRef) -> String {
        if let model = WindowRegistry.shared.model(showing: device.id), !model.deviceName.isEmpty {
            return model.deviceName
        }
        return device.displayName
    }

    private static func describe(_ status: StatusCenter.DeviceStatus) -> String {
        switch status {
        case .available: return String(localized: "Collegato – clic per aprirlo")
        case .opening: return String(localized: "Apertura in corso…")
        case .open: return String(localized: "Aperto in una finestra")
        case .warning(let message): return message
        case .error(let message): return String(localized: "Errore: \(message)")
        }
    }

    private static func dot(for status: StatusCenter.DeviceStatus) -> NSImage {
        let color: NSColor
        switch status {
        case .available, .open: color = StatusIcon.rgb(40, 180, 90)
        case .opening, .warning: color = StatusIcon.rgb(240, 170, 0)
        case .error: color = StatusIcon.rgb(220, 50, 50)
        }
        let image = NSImage(size: NSSize(width: 10, height: 10), flipped: false) { rect in
            let path = NSBezierPath(ovalIn: rect.insetBy(dx: 1, dy: 1))
            NSGradient(colors: [color.blended(withFraction: 0.45, of: .white) ?? color, color])!
                .draw(in: path, relativeCenterPosition: NSPoint(x: -0.3, y: 0.3))
            color.shadow(withLevel: 0.3)?.setStroke()
            path.lineWidth = 0.6
            path.stroke()
            return true
        }
        image.isTemplate = false
        return image
    }

    // MARK: - Azioni

    @objc private func openDevice(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? UInt64,
              let device = monitor.devices.first(where: { $0.id == id }) else { return }
        open(device)
    }

    /// Mostra il telefono: nella finestra che già lo ha aperto, in una finestra libera o in una nuova.
    func open(_ device: MTPDeviceRef) {
        let registry = WindowRegistry.shared
        if let model = registry.model(showing: device.id) {
            model.bringToFront()
            if model.connectionState == .disconnected || model.errorAlert != nil {
                model.retry(device)
            }
        } else if let model = registry.idleModel {
            model.errorAlert = nil
            model.connect(device)
            model.bringToFront()
        } else {
            WindowOpener.shared.open(device)
        }
    }

    @objc private func openNewWindow() {
        NSApp.activate()
        WindowOpener.shared.action?(id: "browser")
    }

    @objc private func openGuide() {
        NSWorkspace.shared.open(AppInfo.guideURL)
    }

    @objc private func rescanDevices() {
        monitor.rescan()
    }
}

/// Delegato dell'app: crea l'icona nella barra di stato e tiene l'app aperta senza finestre.
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        MainActor.assumeIsolated {
            StatusBarController.shared.start()
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    // MARK: - Pannello Quick Look (il delegato dell'app fa parte della catena dei responder)

    override func acceptsPreviewPanelControl(_ panel: QLPreviewPanel!) -> Bool {
        MainActor.assumeIsolated { QuickLookController.shared.isActive }
    }

    override func beginPreviewPanelControl(_ panel: QLPreviewPanel!) {
        MainActor.assumeIsolated { QuickLookController.shared.begin(panel) }
    }

    override func endPreviewPanelControl(_ panel: QLPreviewPanel!) {
        MainActor.assumeIsolated { QuickLookController.shared.end(panel) }
    }
}

/// Legge la NSWindow che contiene una vista SwiftUI.
struct WindowReader: NSViewRepresentable {
    let onWindow: (NSWindow?) -> Void

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async { onWindow(view.window) }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async { onWindow(nsView.window) }
    }
}
