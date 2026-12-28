import AppKit
import Quartz

/// Anteprima rapida (Spazio) con il pannello Quick Look di sistema: mostra i file della cartella aperta,
/// si scorre con le frecce e la selezione nell'elenco segue il file mostrato. I file stanno sul telefono:
/// ognuno viene copiato sul Mac quando serve, più il successivo in anticipo.
@MainActor
final class QuickLookController: NSObject {
    static let shared = QuickLookController()

    private weak var model: BrowserModel?
    private var items: [RemoteItem] = []
    private var startIndex = 0
    private var localURLs: [String: URL] = [:]
    private var loading: Set<String> = []

    /// Vero mentre il pannello mostra i file di una finestra (il delegato dell'app gli passa il controllo).
    var isActive: Bool { model != nil }

    var isVisible: Bool { QLPreviewPanel.sharedPreviewPanelExists() && QLPreviewPanel.shared().isVisible }

    /// Apre il pannello su `files` (in ordine di visualizzazione), partendo da `start`.
    func show(_ files: [RemoteItem], startingAt start: RemoteItem, for model: BrowserModel) {
        if self.model !== model { localURLs = [:] }
        self.model = model
        items = files
        startIndex = files.firstIndex(where: { $0.id == start.id }) ?? 0
        guard let panel = QLPreviewPanel.shared() else { return }
        if panel.isVisible {
            panel.reloadData()
            panel.currentPreviewItemIndex = startIndex
        } else {
            panel.makeKeyAndOrderFront(nil)
        }
    }

    func close() {
        guard isVisible else { return }
        QLPreviewPanel.shared().orderOut(nil)
    }

    // MARK: - Controllo del pannello (chiamati dal delegato dell'app)

    func begin(_ panel: QLPreviewPanel) {
        panel.dataSource = self
        panel.delegate = self
        panel.reloadData()
        panel.currentPreviewItemIndex = startIndex
    }

    func end(_ panel: QLPreviewPanel) {
        panel.dataSource = nil
        panel.delegate = nil
        model = nil
        items = []
    }

    // MARK: - Copie locali

    private func load(_ index: Int) {
        guard items.indices.contains(index), let model else { return }
        let item = items[index]
        guard localURLs[item.path] == nil, !loading.contains(item.path) else { return }
        loading.insert(item.path)
        model.withLocalCopy(of: item) { [weak self] url in
            guard let self else { return }
            self.loading.remove(item.path)
            self.localURLs[item.path] = url
            guard self.isVisible, let panel = QLPreviewPanel.shared(),
                  self.items.indices.contains(panel.currentPreviewItemIndex),
                  self.items[panel.currentPreviewItemIndex].path == item.path else { return }
            panel.refreshCurrentPreviewItem()
        }
    }
}

extension QuickLookController: QLPreviewPanelDataSource {
    nonisolated func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int {
        MainActor.assumeIsolated { items.count }
    }

    nonisolated func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> (any QLPreviewItem)! {
        MainActor.assumeIsolated {
            guard items.indices.contains(index) else { return PreviewItem(url: nil, title: nil) }
            let item = items[index]
            // La selezione nell'elenco segue il file mostrato, come nel Finder.
            if let model, model.selection != [item.id] {
                DispatchQueue.main.async { model.selection = [item.id] }
            }
            load(index)
            load(index + 1)
            return PreviewItem(url: localURLs[item.path], title: item.name)
        }
    }
}

extension QuickLookController: QLPreviewPanelDelegate {
    /// Spazio chiude il pannello, come nel Finder.
    nonisolated func previewPanel(_ panel: QLPreviewPanel!, handle event: NSEvent!) -> Bool {
        guard event.type == .keyDown, event.charactersIgnoringModifiers == " " else { return false }
        MainActor.assumeIsolated { close() }
        return true
    }
}

/// Elemento del pannello: senza URL finché la copia dal telefono non è pronta (il pannello mostra il nome).
private final class PreviewItem: NSObject, QLPreviewItem {
    let previewItemURL: URL?
    let previewItemTitle: String?

    init(url: URL?, title: String?) {
        previewItemURL = url
        previewItemTitle = title
    }
}
