#!/bin/bash
#
# Samsung ML-1640 printer setup for Apple Silicon macOS.
# Idempotent: safe to re-run. Re-run after a macOS reset/upgrade.
#
# What this does:
#   1. Installs Rosetta 2 (the Samsung filter is x86_64-only; arm64 macs need it).
#   2. Installs the vendored Samsung driver files + PPD into /Library/Printers.
#   3. Clears Gatekeeper quarantine so the unsigned filter can run.
#   4. (Re)creates the CUPS print queue over the network -- no GUI needed.
#   5. Prints a test page.
#
# Files come from ./payload (vendored from the now-archived community repo
# MTz12/Samsung-ML-1640-Printer-Ventura-Apple-Silicon), so this works even
# if that GitHub repo disappears.

set -euo pipefail

# ---- config -- edit if your network/printer changes -------------------------
PRINTER_IP="192.168.178.33"
QUEUE_NAME="_192_168_178_33"
QUEUE_DESC="Samsung ML-1640"
# -----------------------------------------------------------------------------

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PAYLOAD="$HERE/payload"
PPD_NAME="Samsung ML-1640 Series.gz"
PPD_DEST="/Library/Printers/PPDs/Contents/Resources/$PPD_NAME"

echo "==> Checking architecture"
if [ "$(uname -m)" = "arm64" ]; then
  if ! /usr/bin/pgrep -q oahd; then
    echo "==> Installing Rosetta 2"
    softwareupdate --install-rosetta --agree-to-license
  else
    echo "    Rosetta 2 already present."
  fi
fi

echo "==> Installing driver files"
sudo mkdir -p /Library/Printers/PPDs/Contents/Resources/
sudo cp -R "$PAYLOAD/Samsung" /Library/Printers/
sudo cp "$PAYLOAD/$PPD_NAME" "$PPD_DEST"

echo "==> Setting permissions"
sudo chown root:admin "$PPD_DEST"
sudo chmod 644 "$PPD_DEST"
sudo chown -R root:wheel /Library/Printers/Samsung
sudo chmod 755 /Library/Printers/Samsung/UPD/Filters/rastertoqpdl \
               /Library/Printers/Samsung/UPD/Filters/pstoqpdl

echo "==> Clearing Gatekeeper quarantine on filters"
sudo xattr -dr com.apple.quarantine /Library/Printers/Samsung 2>/dev/null || true

echo "==> (Re)creating CUPS queue '$QUEUE_NAME' -> socket://$PRINTER_IP"
sudo lpadmin -p "$QUEUE_NAME" -E \
  -v "socket://$PRINTER_IP" \
  -P "$PPD_DEST" \
  -D "$QUEUE_DESC" \
  -o printer-is-shared=false
sudo cupsenable "$QUEUE_NAME"
sudo cupsaccept "$QUEUE_NAME"

echo "==> Printing test page"
printf 'ML-1640 setup OK %s\n' "$(date)" | lpr -P "$QUEUE_NAME"

echo
echo "Done. Watch the log if the page doesn't come out:"
echo "    tail -f /var/log/cups/error_log"
