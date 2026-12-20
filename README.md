# Finder MTP

🇬🇧 English · [🇮🇹 Italiano](README.it.md)

A native macOS app (SwiftUI) to browse the contents of an Android phone connected via USB,
with the look of the Finder.

**📖 User guide: <https://zufolo441.github.io/FinderMTP/>** (also in the app: Help › Finder MTP Help, ⌘?)

## Installation

With Homebrew:

```sh
brew install --cask zufolo441/tap/finder-mtp
```

Or download the DMG or PKG from the [releases](https://github.com/zufolo441/FinderMTP/releases).
The app is not signed with a Developer ID: if macOS blocks it on first launch, go to
**System Settings › Privacy & Security** and click **Open Anyway**.

Requirements: macOS 14 Sonoma or later, Mac with Apple Silicon or Intel.

## Highlights

- Finder-style window: sidebar with phones, storage, Android folders and favorites; list and icon views, Quick Look.
- Copy to and from the Mac, also by drag and drop; keep browsing while copying from the phone.
- Several phones at once, one per window; menu bar icon showing their status.
- Frees the phone from `ptpcamerad` when macOS holds it for photo import.
- No drivers: MTP implemented in Swift on top of IOUSBHost. Italian and English interface.

## Development

Open `FinderMTP.xcodeproj` in Xcode and press ▶︎ (⌘R). There are no external dependencies:
the MTP protocol is implemented in Swift on top of the macOS IOUSBHost framework.

- `FinderMTP/MTP` – PTP/MTP protocol (`PTP.swift`, `MTPConnection.swift`), USB transport (`USBTransport.swift`),
  phone detection (`DeviceMonitor.swift`) and path-based view of the contents (`MTPFileSystem.swift`).
- `FinderMTP/App` – app startup, menus, `BrowserModel` (window state).
- `FinderMTP/Models` – phone items, transfers.
- `FinderMTP/Views` – SwiftUI interface.
- `scripts/genera-icona.swift` – draws the icon and generates all sizes.
- `docs` – user guide (Hugo + Hextra).

Texts live in the String Catalog `FinderMTP/Localizable.xcstrings` (source language: Italian).

## User guide

The guide lives in `docs/` (a [Hugo](https://gohugo.io) site with the [Hextra](https://imfing.github.io/hextra/) theme,
in English and Italian) and is published to GitHub Pages by `.github/workflows/docs.yaml` whenever `docs/` changes.

- Preview: `cd docs && hugo server`, then open <http://localhost:1313/FinderMTP/> (requires Hugo and Go).
- Pages: `docs/content/docs/<page>.md` (English) and `<page>.it.md` (Italian).
- To enable publishing on a fork: Settings › Pages › Source: **GitHub Actions**.

## Distribution

```
./scripts/crea-distribuzione.sh      # dist/FinderMTP-<version>.dmg and .pkg (Universal app)
./scripts/pubblica.sh --prova        # dry run: shows what would be published
./scripts/pubblica.sh                # GitHub release and cask update in the Homebrew tap
```

Publishing is configured in `scripts/pubblica.conf`.

## Known limitations

- Copying a file **to** the phone is a single MTP operation: if you cancel it, it stops at the end
  of the file (which is then deleted), and you can't browse in the meantime.
- Files opened by double-clicking are temporary copies: changes are not copied back to the phone.
- Items can't be moved between folders on the phone (copy them to the Mac and back instead).
- Phones and MTP devices only; cameras in PTP mode are detected but have not been tested.

## License

MIT – see [LICENSE](LICENSE).
