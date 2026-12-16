import SwiftUI

/// Popover con l'elenco dei download e degli upload.
struct TransfersView: View {
    @EnvironmentObject private var model: BrowserModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Trasferimenti").font(.headline)
                Spacer()
                Button("Rimuovi completati") { model.clearFinishedTransfers() }
                    .controlSize(.small)
                    .disabled(!model.visibleTransfers.contains { !$0.isRunning })
            }
            .padding(12)
            Divider()
            if model.visibleTransfers.isEmpty {
                Text("Nessun trasferimento")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 80)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(model.visibleTransfers) { transfer in
                            TransferRow(transfer: transfer)
                            Divider()
                        }
                    }
                }
                .frame(maxHeight: 360)
            }
        }
        .frame(width: 380)
    }
}

private struct TransferRow: View {
    @ObservedObject var transfer: Transfer

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: transfer.direction == .download ? "arrow.down.circle" : "arrow.up.circle")
                .font(.title2)
                .foregroundStyle(iconColor)
            VStack(alignment: .leading, spacing: 3) {
                Text(transfer.name)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if transfer.isRunning {
                    if let fraction = transfer.fraction {
                        ProgressView(value: fraction)
                            .controlSize(.small)
                    } else {
                        ProgressView()
                            .progressViewStyle(.linear)
                            .controlSize(.small)
                    }
                }
                Text(transfer.statusText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 4)
            if transfer.isRunning {
                Button {
                    transfer.cancel()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("Annulla")
            } else if transfer.status == .completed, transfer.direction == .download, let url = transfer.localURL {
                Button {
                    NSWorkspace.shared.activateFileViewerSelecting([url])
                } label: {
                    Image(systemName: "magnifyingglass.circle.fill")
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("Mostra nel Finder")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private var iconColor: Color {
        switch transfer.status {
        case .running: return .accentColor
        case .completed: return .green
        case .failed: return .red
        case .cancelled: return .secondary
        }
    }
}
