# Changelog

🇬🇧 English · [🇮🇹 Italiano](CHANGELOG.it.md)

### 0.24.6 (2026-12-28) - Browse photos in Quick Look
- In Quick Look (Space) the arrow keys move to the previous or next file of the folder, as in the Finder;
  the selection in the list follows the file shown, and each file is copied from the phone only when needed
  (plus the next one in advance, so browsing doesn't wait)
- Space closes the preview again

### 0.23.5 (2026-12-26) - Buy Me a Coffee
- New "Buy Me a Coffee" item in the Help menu, to support development

### 0.22.4 (2026-12-20) - macOS 14 Sonoma support
- Now runs on macOS 14 Sonoma or later (it required macOS 15 Sequoia)
- Before macOS 14.4, the device status in the menu bar icon's menu is shown next to the name (menu items have no subtitle there)

### 0.21.3 (2026-12-20) - User guide
- New user guide, in English and Italian, published at <https://zufolo441.github.io/FinderMTP/>
  (Hugo + Hextra site in `docs/`, published to GitHub Pages by a GitHub Action)
- The guide opens in the interface language from Help › Finder MTP Help (⌘?), the menu bar icon's menu and a link in the About window
- The README now describes the project; usage instructions moved to the guide

### 0.20.2 (2026-12-16) - Menu bar icon
- Colored menu bar icon: gray with no phones, green with phones connected,
  yellow when a phone needs attention (locked, in use by another app, opening), red on errors
- Menu listing the connected phones and their status: a click opens the phone
  (in the window already showing it, in a free window or in a new one)
- The app stays active in the menu bar even after closing all windows
- Fixed the phone status not updating after unlocking

### 0.10.1 (2026-12-16) - Initial release
- Finder-style browser for Android phones connected via USB (MTP protocol)
- Automatic detection of connected and disconnected phones, eject from the sidebar
- Internal storage and SD card as locations; DCIM, Download, Pictures… folders among the favorites
- List and icon views, search, Quick Look, Info panel with free space
- Copy from phone to Mac and from Mac to phone (folders and drag and drop too), with progress and cancellation
- New folder, rename, delete
- MTP protocol written in Swift on IOUSBHost: no external dependencies
- Italian and English interface
