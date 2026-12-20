---
title: Installation
weight: 1
---

Finder MTP requires **macOS 15 Sequoia** or later, on Apple Silicon or Intel Macs. Nothing needs to be installed
on the phone, and no drivers on the Mac.

## With Homebrew

```sh
brew install --cask zufolo441/tap/finder-mtp
```

To update it later: `brew upgrade --cask finder-mtp`.

## By hand

1. Download the latest `FinderMTP-<version>.dmg` (or `.pkg`) from the
   [Releases](https://github.com/zufolo441/FinderMTP/releases) page.
2. Drag **Finder MTP** to the **Applications** folder (or run the PKG installer) and open it.

{{< callout type="warning" >}}
Finder MTP is not signed with a Developer ID. If macOS blocks it on first launch, open
**System Settings › Privacy & Security** and click **Open Anyway**.
{{< /callout >}}

## Uninstall

Quit Finder MTP (from its menu bar icon: **Quit Finder MTP**) and drag it to the Trash,
or run `brew uninstall --cask finder-mtp`.
