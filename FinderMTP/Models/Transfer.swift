import Foundation

/// Un trasferimento (download o upload) visibile nel pannello dei trasferimenti.
@MainActor
final class Transfer: ObservableObject, Identifiable {
    enum Direction {
        case download, upload
    }

    enum Status: Equatable {
        case running, completed, failed(String), cancelled
    }

    let id = UUID()
    let name: String
    let direction: Direction
    /// nil = dimensione totale sconosciuta (es. cartelle): barra indeterminata.
    let totalBytes: UInt64?
    /// Se false, il trasferimento è interno (apertura/anteprima) e non va mostrato in elenco.
    let isVisible: Bool
    var localURL: URL?
    var task: Task<Void, Never>?

    @Published var transferred: UInt64 = 0
    @Published var status: Status = .running

    init(name: String, direction: Direction, totalBytes: UInt64?, localURL: URL?, isVisible: Bool = true) {
        self.name = name
        self.direction = direction
        self.totalBytes = totalBytes
        self.localURL = localURL
        self.isVisible = isVisible
    }

    var fraction: Double? {
        guard let totalBytes else { return nil }
        if totalBytes == 0 { return status == .completed ? 1 : 0 }
        return min(1, Double(transferred) / Double(totalBytes))
    }

    var isRunning: Bool { status == .running }

    var statusText: String {
        let done = ByteCountFormatter.string(fromByteCount: Int64(clamping: transferred), countStyle: .file)
        switch status {
        case .running:
            if let totalBytes {
                let total = ByteCountFormatter.string(fromByteCount: Int64(clamping: totalBytes), countStyle: .file)
                return String(localized: "\(done) di \(total)")
            }
            return direction == .download ? String(localized: "\(done) scaricati") : String(localized: "\(done) caricati")
        case .completed:
            return direction == .download ? String(localized: "Scaricato – \(done)") : String(localized: "Caricato – \(done)")
        case .failed(let message):
            return String(localized: "Errore: \(message)")
        case .cancelled:
            return String(localized: "Annullato")
        }
    }

    func cancel() {
        task?.cancel()
    }
}

/// Contatore di byte thread-safe che notifica l'interfaccia al massimo 10 volte al secondo.
final class ProgressCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var bytes: UInt64 = 0
    private var lastPublish = Date.distantPast
    private let onUpdate: @Sendable (UInt64) -> Void

    init(onUpdate: @escaping @Sendable (UInt64) -> Void) {
        self.onUpdate = onUpdate
    }

    func add(_ n: UInt64) {
        lock.lock()
        bytes += n
        let now = Date()
        let publish = now.timeIntervalSince(lastPublish) > 0.1
        if publish { lastPublish = now }
        let value = bytes
        lock.unlock()
        if publish { onUpdate(value) }
    }

    var value: UInt64 {
        lock.lock()
        defer { lock.unlock() }
        return bytes
    }
}
