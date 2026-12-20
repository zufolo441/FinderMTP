# Finder MTP

[🇬🇧 English](README.md) · 🇮🇹 Italiano

App macOS nativa (SwiftUI) per sfogliare il contenuto di un telefono Android collegato via USB,
con l'aspetto del Finder.

**📖 Guida utente: <https://zufolo441.github.io/FinderMTP/it/>** (anche nell'app: Aiuto › Guida di Finder MTP, ⌘?)

## Installazione

Con Homebrew:

```sh
brew install --cask zufolo441/tap/finder-mtp
```

Oppure scarica il DMG o il PKG dalle [release](https://github.com/zufolo441/FinderMTP/releases).
L'app non è firmata con un Developer ID: se al primo avvio macOS la blocca, vai in
**Impostazioni di Sistema › Privacy e sicurezza** e premi **Apri comunque**.

Requisiti: macOS 14 Sonoma o successivo, Mac con Apple Silicon o Intel.

## In evidenza

- Finestra come quella del Finder: barra laterale con telefoni, memorie, cartelle Android e preferiti; vista a elenco e a icone, Anteprima rapida.
- Copia da e verso il Mac, anche trascinando; puoi navigare mentre copi dal telefono.
- Più telefoni insieme, uno per finestra; icona nella barra dei menu con il loro stato.
- Libera il telefono da `ptpcamerad` quando macOS lo occupa per importare le foto.
- Nessun driver: MTP implementato in Swift sopra IOUSBHost. Interfaccia in italiano e inglese.

## Sviluppo

Apri `FinderMTP.xcodeproj` con Xcode e premi ▶︎ (⌘R). Non ci sono dipendenze esterne:
il protocollo MTP è implementato in Swift sopra il framework IOUSBHost di macOS.

- `FinderMTP/MTP` – protocollo PTP/MTP (`PTP.swift`, `MTPConnection.swift`), trasporto USB (`USBTransport.swift`),
  rilevamento dei telefoni (`DeviceMonitor.swift`) e vista a percorsi del contenuto (`MTPFileSystem.swift`).
- `FinderMTP/App` – avvio dell'app, menu, `BrowserModel` (stato della finestra).
- `FinderMTP/Models` – elementi del telefono, trasferimenti.
- `FinderMTP/Views` – interfaccia SwiftUI.
- `scripts/genera-icona.swift` – disegna l'icona e genera tutte le dimensioni.
- `docs` – guida utente (Hugo + Hextra).

I testi sono nel String Catalog `FinderMTP/Localizable.xcstrings` (lingua di partenza: italiano).

## Guida utente

La guida è in `docs/` (un sito [Hugo](https://gohugo.io) con il tema [Hextra](https://imfing.github.io/hextra/),
in inglese e italiano) e viene pubblicata su GitHub Pages da `.github/workflows/docs.yaml` a ogni modifica di `docs/`.

- Anteprima: `cd docs && hugo server`, poi apri <http://localhost:1313/FinderMTP/> (servono Hugo e Go).
- Pagine: `docs/content/docs/<pagina>.md` (inglese) e `<pagina>.it.md` (italiano).
- Per attivare la pubblicazione su un fork: Settings › Pages › Source: **GitHub Actions**.

## Distribuzione

```
./scripts/crea-distribuzione.sh      # dist/FinderMTP-<versione>.dmg e .pkg (app Universal)
./scripts/pubblica.sh --prova        # mostra cosa verrebbe pubblicato
./scripts/pubblica.sh                # release su GitHub e aggiornamento del cask nel tap Homebrew
```

La configurazione della pubblicazione è in `scripts/pubblica.conf`.

## Limiti noti

- La copia di un file **verso** il telefono avviene in un'unica operazione MTP: se la annulli,
  si ferma alla fine del file (che poi viene eliminato), e nel frattempo non si può navigare.
- I file aperti con doppio clic sono copie temporanee: le modifiche non vengono ricopiate sul telefono.
- Non si possono spostare elementi tra cartelle del telefono (si può copiarli sul Mac e poi di nuovo sul telefono).
- Solo telefoni e dispositivi MTP; le fotocamere in modalità PTP vengono riconosciute ma non sono state provate.

## Licenza

MIT – vedi [LICENSE](LICENSE).
