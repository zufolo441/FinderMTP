import SwiftUI

/// Dati mostrati nella finestra "Informazioni su Finder MTP".
enum AppInfo {
    static let author = "Francesco Consumi"
    static let repositoryURL = URL(string: "https://github.com/zufolo441/FinderMTP")!
    static let licenseName = "MIT"
    /// Guida utente online (sorgenti in docs/), nella lingua dell'interfaccia.
    /// Pagina "Buy Me a Coffee" dell'autore.
    static let coffeeURL = URL(string: "https://buymeacoffee.com/zufolo441")!

    static var guideURL: URL {
        let italian = Bundle.main.preferredLocalizations.first?.hasPrefix("it") ?? false
        return URL(string: "https://zufolo441.github.io/FinderMTP/\(italian ? "it/" : "")docs/")!
    }
    static var repositoryLabel: String {
        (repositoryURL.host() ?? "") + repositoryURL.path()
    }

    private static func infoValue(_ key: String) -> String {
        Bundle.main.object(forInfoDictionaryKey: key) as? String ?? ""
    }

    static var name: String {
        let display = infoValue("CFBundleDisplayName")
        return display.isEmpty ? infoValue("CFBundleName") : display
    }
    static var version: String { infoValue("CFBundleShortVersionString") }
    static var build: String { infoValue("CFBundleVersion") }
    static var copyright: String { infoValue("NSHumanReadableCopyright") }
}

/// Finestra modale con le informazioni sul programma.
struct AboutView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .interpolation(.high)
                .frame(width: 112, height: 112)
                .padding(.top, 28)

            Text(AppInfo.name)
                .font(.title.weight(.semibold))
                .padding(.top, 10)

            Text("Versione \(AppInfo.version) (\(AppInfo.build))")
                .font(.callout)
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
                .padding(.top, 2)

            Text("Sfoglia i file di un telefono Android collegato via USB,\ncome faresti con il Finder.")
                .font(.callout)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 14)
                .padding(.horizontal, 24)

            Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 6) {
                GridRow {
                    Text("Autore:").foregroundStyle(.secondary).gridColumnAlignment(.trailing)
                    Text(AppInfo.author)
                }
                GridRow {
                    Text("Licenza:").foregroundStyle(.secondary)
                    Text(AppInfo.licenseName)
                }
                GridRow {
                    Text("Sorgenti:").foregroundStyle(.secondary)
                    Link(AppInfo.repositoryLabel, destination: AppInfo.repositoryURL)
                }
                GridRow {
                    Text("Guida:").foregroundStyle(.secondary)
                    Link("Guida utente di Finder MTP", destination: AppInfo.guideURL)
                }
            }
            .font(.callout)
            .padding(.top, 16)

            if !AppInfo.copyright.isEmpty {
                Text(AppInfo.copyright)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .padding(.top, 16)
            }

            Button("Chiudi") { dismiss() }
                .keyboardShortcut(.defaultAction)
                .controlSize(.large)
                .padding(.top, 18)
                .padding(.bottom, 22)
        }
        .frame(width: 380)
    }
}
