# ChangeLog

[🇬🇧 English](CHANGELOG.md) · 🇮🇹 Italiano

### 0.24.6 (28/12/2026) - Scorrere le foto nell'anteprima
- Nell'anteprima rapida (Spazio) le frecce passano al file precedente o successivo della cartella, come nel Finder;
  la selezione nell'elenco segue il file mostrato, e ogni file viene copiato dal telefono solo quando serve
  (più il successivo in anticipo, così lo scorrimento non aspetta)
- Spazio chiude di nuovo l'anteprima

### 0.23.5 (26/12/2026) - Offrimi un caffè
- Nuova voce "Offrimi un caffè" nel menu Aiuto, per sostenere lo sviluppo

### 0.22.4 (20/12/2026) - Supporto per macOS 14 Sonoma
- Ora funziona su macOS 14 Sonoma o successivo (prima richiedeva macOS 15 Sequoia)
- Prima di macOS 14.4 lo stato dei dispositivi nel menu dell'icona nella barra dei menu è mostrato accanto al nome (lì le voci di menu non hanno il sottotitolo)

### 0.21.3 (20/12/2026) - Guida utente
- Nuova guida utente, in italiano e inglese, pubblicata su <https://zufolo441.github.io/FinderMTP/it/>
  (sito Hugo + Hextra in `docs/`, pubblicato su GitHub Pages da una GitHub Action)
- La guida si apre nella lingua dell'interfaccia da Aiuto › Guida di Finder MTP (⌘?), il menu dell'icona nella barra dei menu e un link nella finestra Informazioni
- Il README ora descrive il progetto; le istruzioni d'uso sono passate nella guida

### 0.20.2 (16/12/2026) - Icona nella barra di stato
- Icona colorata nella barra di stato: grigia senza telefoni, verde con telefoni collegati,
  gialla se un telefono richiede attenzione (bloccato, in uso da un'altra app, in apertura), rossa in caso di errore
- Menu con l'elenco dei telefoni collegati e il loro stato: un clic apre il telefono
  (nella finestra che lo mostra già, in una finestra libera o in una nuova)
- L'app resta attiva nella barra di stato anche dopo aver chiuso tutte le finestre
- Debug aggiornamento stato telefono dopo sblocco.
- 
### 0.10.1 (16/12/2026) - Versione iniziale
- Browser in stile Finder per i telefoni Android collegati via USB (protocollo MTP)
- Rilevamento automatico dei telefoni collegati e scollegati, espulsione dalla barra laterale
- Memoria interna e scheda SD come posizioni; cartelle DCIM, Download, Pictures… tra i preferiti
- Vista a elenco e a icone, ricerca, Anteprima rapida, pannello Informazioni con lo spazio libero
- Copia dal telefono al Mac e dal Mac al telefono (anche cartelle e trascinamento), con avanzamento e annullamento
- Nuova cartella, rinomina, eliminazione
- Protocollo MTP scritto in Swift su IOUSBHost: nessuna dipendenza esterna
- Interfaccia in italiano e inglese
