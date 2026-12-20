---
title: Troubleshooting
weight: 6
---

## "The phone is in use by another app"

Only one app at a time can talk to the phone. Quit **Image Capture**, **Photos**, **Android File Transfer**
or other apps that use it, then try again.

Often the phone is held by **`ptpcamerad`**, the service macOS starts by itself to import photos.
Choose **Free the Phone and Try Again** in the alert: Finder MTP quits that service and reconnects.

## The phone doesn't appear

- Check that the phone is **unlocked** and set to **File transfer** (not "Charging only" or "PTP").
- Try another cable or another USB port: many cables only charge.
- Choose **Device › Search for Phones Again**.
- Unplug and plug the phone back in.

## The phone is locked

Unlock it: the window updates by itself. If it doesn't, eject the phone and reconnect it.

## A copy is very slow or stops

MTP is slower than a USB drive, especially with many small files. Keep the phone unlocked during long copies:
some phones stop MTP when the screen turns off.
