# Finder MTP

🇮🇹 Italiano · [🇬🇧 English](README.en.md)

App macOS nativa (SwiftUI) per sfogliare il contenuto di un telefono Android collegato via USB,
con l'aspetto del Finder.

## Installazione

Con Homebrew:

```sh
brew install --cask zufolo441/tap/finder-mtp
```

Oppure scarica il DMG o il PKG dalle [release](https://github.com/zufolo441/FinderMTP/releases).
L'app non è firmata con un Developer ID: se al primo avvio macOS la blocca, vai in
**Impostazioni di Sistema › Privacy e sicurezza** e premi **Apri comunque**.

Requisiti: macOS 15 o successivo, Mac con Apple Silicon o Intel.

## Uso

1. Collega il telefono al Mac con un cavo USB e sbloccalo.
2. Sul telefono tocca la notifica **Ricarica tramite USB** e scegli **Trasferimento file**.
3. Apri Finder MTP: il telefono compare in **Dispositivi** e viene aperto da solo.

Se Finder MTP dice che il telefono è **in uso da un'altra app**, chiudi Acquisizione Immagine, Foto
o Android File Transfer. Spesso il telefono è occupato da `ptpcamerad`, il servizio che macOS avvia
per importare le foto: dall'avviso scegli **Libera il telefono e riprova** e Finder MTP lo chiude per te.

## Funzioni

- Barra laterale con i telefoni collegati (con espulsione), le memorie (memoria interna, scheda SD)
  e le cartelle standard di Android (DCIM, Download, Pictures, Documents, Music, Movies) più i tuoi preferiti,
  ricordati per ogni telefono.
- Vista a elenco (colonne ordinabili: nome, data, dimensione, tipo) e a icone, ricerca nella cartella.
- Barra strumenti: Indietro/Avanti, vista, Azioni, Copia sul telefono, Copia sul Mac, Trasferimenti,
  **Dispositivi**, Informazioni.
- Copia dal telefono al Mac (anche di cartelle) in ~/Download o in una cartella a scelta, o trascinando i file nel Finder.
- Copia dal Mac al telefono, anche trascinando file e cartelle nella finestra o su una cartella.
- Avanzamento e annullamento dei trasferimenti; durante una copia dal telefono si può continuare a navigare.
- Nuova cartella, rinomina, eliminazione, copia percorso.
- Doppio clic su un file: lo apre con l'app predefinita. Spazio: Anteprima rapida.
- Pannello Informazioni (⌘I) con date, dimensioni e spazio libero della memoria.
- Più finestre (⌘N), ognuna con un telefono diverso.
- Icona nella barra di stato: grigia senza telefoni, verde con telefoni collegati, gialla se un telefono
  richiede attenzione (bloccato, in uso da un'altra app), rossa in caso di errore. Il menu elenca i telefoni
  collegati: un clic apre quello scelto. L'app resta attiva nella barra di stato anche senza finestre aperte.
- Interfaccia in italiano e inglese: la lingua segue le impostazioni di sistema.

## Scorciatoie

| Azione | Tasti |
|---|---|
| Nuova cartella | ⇧⌘N |
| Apri / Cartella superiore | ⌘↓ / ⌘↑ |
| Indietro / Avanti | ⌘[ / ⌘] |
| Memoria principale | ⇧⌘H |
| Vai alla cartella | ⇧⌘G |
| Copia sul Mac / sul telefono | ⌥⌘S / ⌘U |
| Elimina | ⌘⌫ |
| Icone / Elenco | ⌘1 / ⌘2 |
| File nascosti | ⇧⌘. |
| Aggiorna | ⌘R |
| Espelli | ⌘E |

## Sviluppo

Apri `FinderMTP.xcodeproj` con Xcode e premi ▶︎ (⌘R). Non ci sono dipendenze esterne:
il protocollo MTP è implementato in Swift sopra il framework IOUSBHost di macOS.

- `FinderMTP/MTP` – protocollo PTP/MTP (`PTP.swift`, `MTPConnection.swift`), trasporto USB (`USBTransport.swift`),
  rilevamento dei telefoni (`DeviceMonitor.swift`) e vista a percorsi del contenuto (`MTPFileSystem.swift`).
- `FinderMTP/App` – avvio dell'app, menu, `BrowserModel` (stato della finestra).
- `FinderMTP/Models` – elementi del telefono, trasferimenti.
- `FinderMTP/Views` – interfaccia SwiftUI.
- `scripts/genera-icona.swift` – disegna l'icona e genera tutte le dimensioni.

I testi sono nel String Catalog `FinderMTP/Localizable.xcstrings` (lingua di partenza: italiano).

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
