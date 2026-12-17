# Finder MTP

[🇮🇹 Italiano](README.md) · 🇬🇧 English

A native macOS app (SwiftUI) to browse the contents of an Android phone connected via USB,
with the look of the Finder.

## Installation

With Homebrew:

```sh
brew install --cask zufolo441/tap/finder-mtp
```

Or download the DMG or PKG from the [releases](https://github.com/zufolo441/FinderMTP/releases).
The app is not signed with a Developer ID: if macOS blocks it on first launch, go to
**System Settings › Privacy & Security** and click **Open Anyway**.

Requirements: macOS 15 or later, Mac with Apple Silicon or Intel.

## Usage

1. Connect the phone to the Mac with a USB cable and unlock it.
2. On the phone, tap the **Charging this device via USB** notification and choose **File transfer**.
3. Open Finder MTP: the phone appears under **Devices** and opens automatically.

If Finder MTP says the phone is **in use by another app**, quit Image Capture, Photos
or Android File Transfer. The phone is often held by `ptpcamerad`, the service macOS starts
to import photos: choose **Free the Phone and Try Again** in the alert and Finder MTP quits it for you.

## Features

- Sidebar with the connected phones (with eject), their storage (internal storage, SD card)
  and the standard Android folders (DCIM, Download, Pictures, Documents, Music, Movies) plus your favorites,
  remembered for each phone.
- List view (sortable columns: name, date, size, kind) and icon view, search within the folder.
- Toolbar: Back/Forward, view, Actions, Copy to Phone, Copy to Mac, Transfers, **Devices**, Info.
- Copy from the phone to the Mac (folders too) into ~/Downloads or a folder of your choice, or by dragging files to the Finder.
- Copy from the Mac to the phone, also by dragging files and folders into the window or onto a folder.
- Transfer progress and cancellation; you can keep browsing while copying from the phone.
- New folder, rename, delete, copy path.
- Double-click a file to open it with the default app. Space: Quick Look.
- Info panel (⌘I) with dates, sizes and free storage space.
- Multiple windows (⌘N), each with a different phone.
- Menu bar icon: gray with no phones, green with phones connected, yellow when a phone needs
  attention (locked, in use by another app), red on errors. Its menu lists the connected phones:
  click one to open it. The app stays in the menu bar even with no windows open.
- Italian and English interface: the language follows the system settings.

## Shortcuts

| Action | Keys |
|---|---|
| New folder | ⇧⌘N |
| Open / Enclosing folder | ⌘↓ / ⌘↑ |
| Back / Forward | ⌘[ / ⌘] |
| Main storage | ⇧⌘H |
| Go to folder | ⇧⌘G |
| Copy to Mac / to phone | ⌥⌘S / ⌘U |
| Delete | ⌘⌫ |
| Icons / List | ⌘1 / ⌘2 |
| Hidden files | ⇧⌘. |
| Refresh | ⌘R |
| Eject | ⌘E |

## Development

Open `FinderMTP.xcodeproj` in Xcode and press ▶︎ (⌘R). There are no external dependencies:
the MTP protocol is implemented in Swift on top of the macOS IOUSBHost framework.

- `FinderMTP/MTP` – PTP/MTP protocol (`PTP.swift`, `MTPConnection.swift`), USB transport (`USBTransport.swift`),
  phone detection (`DeviceMonitor.swift`) and path-based view of the contents (`MTPFileSystem.swift`).
- `FinderMTP/App` – app startup, menus, `BrowserModel` (window state).
- `FinderMTP/Models` – phone items, transfers.
- `FinderMTP/Views` – SwiftUI interface.
- `scripts/genera-icona.swift` – draws the icon and generates all sizes.

Texts live in the String Catalog `FinderMTP/Localizable.xcstrings` (source language: Italian).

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
