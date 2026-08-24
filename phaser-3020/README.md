# Xerox Phaser 3020 — Apple Silicon macOS setup

Same idea as the [ML-1640 installer](../README.md), for the **Xerox Phaser
3020**: a one-shot, idempotent script that gets the printer working on
**Apple Silicon (arm64) macOS** from the command line.

```bash
cd phaser-3020

# network printer:
PRINTER_IP=192.168.178.34 bash install.sh

# or USB (auto-detected):
bash install.sh
```

Re-run any time — it's safe to run repeatedly.

## Try AirPrint first (Wi-Fi models, no driver at all)

The Phaser 3020BI is **AirPrint-ready**. If yours is on Wi-Fi, modern macOS
can print to it with *no* driver, no Rosetta, nothing from this repo:

- **GUI:** System Settings → Printers & Scanners → Add — it appears via
  Bonjour; add it with the default (AirPrint) driver.
- **CLI:** `sudo lpadmin -p Phaser_3020 -E -v "ipp://<printer ip>/ipp/print" -m everywhere`

This is Xerox's own recommendation for macOS 13+ and the most future-proof
setup. Use the driver route below when the printer is connected over **USB**
(AirPrint doesn't do USB), or when its 2.4 GHz-only Wi-Fi won't cooperate
with your network.

## What `install.sh` does

1. Installs **Rosetta 2** (Xerox's `rastertospl` filter is x86_64-only;
   arm64 Macs need Rosetta to run it).
2. Locates the official Xerox driver DMG — a path you pass as `$1`, a copy
   next to the script or in `~/Downloads`, else downloads
   `Xerox_Phaser_3020_Driver_1.06.00.dmg` from Xerox's download server —
   and installs the `.pkg` inside it (filters, PPD, everything), retrying
   with `-allowUntrusted` if macOS balks at the aged package signature.
3. Clears Gatekeeper quarantine on the installed filters.
4. (Re)creates the CUPS queue — `socket://$PRINTER_IP` if `PRINTER_IP` is
   set, otherwise it auto-detects a USB-connected 3020 via `lpinfo -v`.
5. Prints a test page.

Steps 2–3 are skipped when the driver is already installed, so re-runs are
cheap and offline.

### If the auto-download fails

Xerox serves the file from `download.support.xerox.com`; if the URL layout
changes, download **“Phaser 3020 Mac Driver”** (v1.06.00, 8.6 MB) yourself
from the official page:

> https://www.support.xerox.com/en-us/product/phaser-3020/content/147163

then either pass its path — `bash install.sh ~/Downloads/Xerox_Phaser_3020_Driver_1.06.00.dmg`
— or just drop the DMG into this folder; the script prefers a local copy.
(Committing the DMG into this folder also makes the repo self-contained,
ML-1640-style, if you're comfortable redistributing it.)

## Why this is needed (the gotchas)

- The Phaser 3020 is a **Samsung-built, host-based printer** (Samsung Xpress
  M2020 family) — it only speaks Samsung's **SPL**, driven by the
  `rastertospl` CUPS filter from Xerox's driver package.
- That's a **newer SPL generation than the ML-1640's QPDL/SPL2** — SPLiX
  does **not** support it, so unlike the ML-1640 there is *no* open-source
  filter to fall back on.
- Xerox's last macOS driver is **1.06.00 (March 2020)**, built for macOS
  10.15–12; Xerox has said there will be **no drivers beyond macOS 12**.
  The binaries are **Intel-only** → **Rosetta 2 required** on Apple Silicon.
- It still works on macOS 13/14/15 (incl. M-series Macs) installed this way
  — confirmed in [this Apple Communities thread](https://discussions.apple.com/thread/255887118).
- The package signature is old and the filters unsigned by today's rules →
  `-allowUntrusted` fallback + quarantine clearing.

## USB notes

With the printer on USB, run plain `bash install.sh` — it finds the device URI
itself. To do it by hand:

```bash
lpinfo -v | grep -i 3020
# e.g. direct usb://Xerox/Phaser%203020?serial=XXXXXXXX

sudo lpadmin -p Phaser_3020 -E \
  -v "usb://Xerox/Phaser%203020?serial=XXXXXXXX" \
  -P "/Library/Printers/PPDs/Contents/Resources/Xerox Phaser 3020.gz" \
  -D "Xerox Phaser 3020" -o printer-is-shared=false
```

## Troubleshooting

- Nothing prints, queue says **“Filter failed”** → quarantine or Rosetta:
  re-run `bash install.sh`, then check `tail -f /var/log/cups/error_log`.
- **`Bad CPU type`** in the log → Rosetta 2 missing:
  `softwareupdate --install-rosetta --agree-to-license`.
- Queue with the printer's own name keeps reappearing broken → delete it and
  keep the one this script creates, or re-add via AirPrint instead.
- If a future macOS drops x86_64 support entirely, the Rosetta route dies;
  switch to **AirPrint** (Wi-Fi) or print through a Linux box running
  Xerox's Unified Linux Driver and share it over IPP.

## Credits & licensing

The driver package is Xerox's official "Phaser 3020 Mac Driver" and remains
the property of Xerox / its licensors; this repo does **not** redistribute
it — the script fetches it from Xerox's own servers (or uses a copy you
downloaded). The script and this document are MIT-licensed like the rest of
the repo — see [`LICENSE`](../LICENSE).
