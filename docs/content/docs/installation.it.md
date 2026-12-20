---
title: Installazione
weight: 1
---

Finder MTP richiede **macOS 15 Sequoia** o successivo, su Mac con Apple Silicon o Intel. Non serve installare
niente sul telefono, né driver sul Mac.

## Con Homebrew

```sh
brew install --cask zufolo441/tap/finder-mtp
```

Per aggiornarlo in seguito: `brew upgrade --cask finder-mtp`.

## A mano

1. Scarica l'ultimo `FinderMTP-<versione>.dmg` (o `.pkg`) dalla pagina
   [Releases](https://github.com/zufolo441/FinderMTP/releases).
2. Trascina **Finder MTP** nella cartella **Applicazioni** (o esegui il PKG) e aprilo.

{{< callout type="warning" >}}
Finder MTP non è firmata con un Developer ID. Se macOS la blocca al primo avvio, apri
**Impostazioni di Sistema › Privacy e sicurezza** e fai clic su **Apri comunque**.
{{< /callout >}}

## Disinstallazione

Esci da Finder MTP (dalla sua icona nella barra dei menu: **Esci da Finder MTP**) e trascinala nel Cestino,
oppure esegui `brew uninstall --cask finder-mtp`.
