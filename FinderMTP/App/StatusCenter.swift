import Foundation

/// Stato di ciascun telefono collegato, raccolto da tutte le finestre, per l'icona nella barra di stato.
@MainActor
final class StatusCenter: ObservableObject {
    static let shared = StatusCenter()

    enum DeviceStatus: Equatable {
        /// Collegato, non aperto in nessuna finestra.
        case available
        /// Apertura in corso.
        case opening
        /// Aperto in una finestra.
        case open
        /// Problema che l'utente può risolvere (telefono bloccato, in uso da un'altra app).
        case warning(String)
        /// Errore (apertura non riuscita, collegamento interrotto).
        case error(String)
    }

    @Published private(set) var statuses: [UInt64: DeviceStatus] = [:]

    private init() {}

    func set(_ status: DeviceStatus, for id: UInt64) {
        statuses[id] = status
    }

    func clear(_ id: UInt64) {
        statuses.removeValue(forKey: id)
    }

    func status(of id: UInt64) -> DeviceStatus {
        statuses[id] ?? .available
    }

    /// Colore dell'icona: grigio senza telefoni, verde se tutto va bene,
    /// giallo con avvisi o aperture in corso, rosso con errori.
    func overallState(devices: [MTPDeviceRef]) -> StatusIconState {
        guard !devices.isEmpty else { return .idle }
        let current = devices.map { status(of: $0.id) }
        if current.contains(where: { if case .error = $0 { return true } else { return false } }) {
            return .error
        }
        if current.contains(where: {
            switch $0 {
            case .warning, .opening: return true
            default: return false
            }
        }) {
            return .warning
        }
        return .connected
    }

    /// Dimentica gli stati dei telefoni scollegati.
    func prune(keeping devices: [MTPDeviceRef]) {
        let ids = Set(devices.map(\.id))
        for id in statuses.keys where !ids.contains(id) {
            statuses.removeValue(forKey: id)
        }
    }
}
