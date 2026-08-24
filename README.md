# Samsung ML-1640 — Apple Silicon macOS setup

A one-shot, idempotent installer that gets a **Samsung ML-1640** laser printer
working on **Apple Silicon (arm64) macOS**, driven from the command line — no
GUI clicking, no compiling.

```bash
git clone https://github.com/rnevet/samsung-ml1640-apple-silicon.git
cd samsung-ml1640-apple-silicon
./install.sh
```

Re-run any time (after a macOS reset/upgrade, or if the queue breaks) — it's safe
to run repeatedly.

## What it does

1. Installs **Rosetta 2** (the only available `rastertoqpdl` filter is x86_64-only;
   arm64 Macs need Rosetta to run it).
2. Installs the Samsung driver files + PPD into `/Library/Printers`.
3. Clears Gatekeeper quarantine so the unsigned filter can run.
4. (Re)creates the CUPS print queue over the network via `lpadmin` — no GUI.
5. Prints a test page.

## Configuration

Edit the config block at the top of [`install.sh`](install.sh) for your network:

```bash
PRINTER_IP="192.168.178.33"     # your printer's IP
QUEUE_NAME="_192_168_178_33"    # CUPS queue name
QUEUE_DESC="Samsung ML-1640"
```

The printer must be reachable over raw TCP port 9100 (`socket://`).

### Locally connected (USB) instead of network

`install.sh` defaults to a network (`socket://`) printer. If the ML-1640 is
plugged in over **USB**, the driver install steps are identical — only the queue
creation differs, because the device URI is a `usb://` path instead of an IP.

1. Plug in the printer, then find its device URI:

   ```bash
   lpinfo -v | grep -i samsung
   # e.g. direct usb://Samsung/ML-1640?serial=XXXXXXXX
   ```

2. Create the queue with that URI and the installed PPD:

   ```bash
   sudo lpadmin -p ML-1640 -E \
     -v "usb://Samsung/ML-1640?serial=XXXXXXXX" \
     -P "/Library/Printers/PPDs/Contents/Resources/Samsung ML-1640 Series.gz" \
     -D "Samsung ML-1640" -o printer-is-shared=false
   ```

   (Paste the exact URI from step 1.) Everything else — Rosetta, the driver files,
   clearing quarantine — is the same; run `install.sh` once for those, or just do
   the file-install portion and skip the `socket://` queue line.

## Why this is needed (the gotchas)

- The ML-1640 only speaks **QPDL / SPL2** — it needs the `rastertoqpdl` CUPS filter.
- SPLiX (the open-source QPDL driver) is abandoned and has **no native arm64 build**.
- The only no-compile filter binary is **Samsung's**, which is **x86_64-only**
  (no arm64 slice) → **Rosetta 2 is required**.
- That binary is **unsigned** → Gatekeeper quarantine must be cleared.

## If a future macOS drops x86_64 / libstdc++

The Rosetta route will fail with `Library not loaded: .../libstdc++.6.dylib` or
`Bad CPU type`. Native-arm64 fallbacks:

- Build **[foo2zjs](https://github.com/koenkooi/foo2zjs)** from source (has `INSTALL.osx`).
- Or run the driver on a Linux box/VM (SPLiX / foo2zjs) and print to it over IPP.

## Related: Xerox Phaser 3020

The same treatment for the **Xerox Phaser 3020** — also a Samsung-built
printer, but a newer SPL generation with no SPLiX fallback — lives in
[`phaser-3020/`](phaser-3020/): same Rosetta trick, driven by Xerox's
official driver package instead of a vendored payload (and its Wi-Fi model
can skip drivers entirely via AirPrint).

## Credits & licensing

The driver files under [`payload/Samsung/`](payload/Samsung/) originate from
Samsung's official macOS driver, repackaged for Apple Silicon by the community
repo **[MTz12/Samsung-ML-1640-Printer-Ventura-Apple-Silicon](https://github.com/MTz12/Samsung-ML-1640-Printer-Ventura-Apple-Silicon)**.
They are the property of Samsung / their respective owners and are bundled here
purely for convenience. If you are the rights holder and want them removed, open
an issue.

The scripts and documentation in this repository are MIT-licensed — see
[`LICENSE`](LICENSE).
