#!/bin/bash
#
# Xerox Phaser 3020 printer setup for Apple Silicon macOS.
# Idempotent: safe to re-run. Re-run after a macOS reset/upgrade.
#
# The Phaser 3020 is a Samsung-built host-based printer (Samsung Xpress M2020
# family). It speaks SPL and needs Xerox's rastertospl CUPS filter, which is
# x86_64-only -- so arm64 Macs need Rosetta 2, same story as the ML-1640.
# Note: this is a NEWER SPL than the ML-1640's QPDL/SPL2; SPLiX does NOT
# support it, so Xerox's own driver is the only filter that works.
#
# Unlike the ML-1640, the driver payload is not vendored in this repo: this
# script installs Xerox's official "Phaser 3020 Mac Driver" package
# (Xerox_Phaser_3020_Driver_1.06.00.dmg -- built for macOS 10.15-12, still
# works on later macOS under Rosetta). It looks for the DMG locally first,
# then tries to download it from Xerox.
#
# Usage:
#   PRINTER_IP=192.168.178.34 bash install.sh        # network queue (socket://)
#   bash install.sh                                # USB queue (auto-detected)
#   bash install.sh path/to/Xerox_Phaser_3020_Driver_1.06.00.dmg   # offline DMG
#
# If the auto-download fails, fetch the DMG yourself ("Phaser 3020 Mac
# Driver", 8.6 MB) from
#   https://www.support.xerox.com/en-us/product/phaser-3020/content/147163
# and pass its path as the first argument (or drop it next to this script).

set -euo pipefail

# ---- config -- edit or override via environment -----------------------------
PRINTER_IP="${PRINTER_IP:-}"            # empty => USB mode (auto-detect)
QUEUE_NAME="${QUEUE_NAME:-Phaser_3020}"
QUEUE_DESC="${QUEUE_DESC:-Xerox Phaser 3020}"
DRIVER_VERSION="1.06.00"
# -----------------------------------------------------------------------------

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DMG_ARG="${1:-}"
PPD_DIR="/Library/Printers/PPDs/Contents/Resources"
MOUNT=""

cleanup() {
  if [ -n "$MOUNT" ] && [ -d "$MOUNT" ]; then
    hdiutil detach "$MOUNT" -quiet 2>/dev/null || true
  fi
}
trap cleanup EXIT

find_installed_ppd() {
  find "$PPD_DIR" -iname '*phaser*3020*' -print 2>/dev/null | head -1 || true
}

# Candidate DMGs already on disk (next to this script, or in ~/Downloads).
find_local_dmg() {
  find "$HERE" "$HOME/Downloads" -maxdepth 1 -iname 'xerox*3020*driver*.dmg' \
    -print 2>/dev/null | head -1 || true
}

# Reject Akamai error pages etc.: a real UDIF disk image is multi-MB binary.
looks_like_dmg() {
  [ -f "$1" ] || return 1
  [ "$(stat -f%z "$1" 2>/dev/null || echo 0)" -ge 2000000 ] || return 1
  case "$(file -b "$1")" in
    *HTML*|*text*) return 1 ;;
  esac
  return 0
}

echo "==> Checking architecture"
if [ "$(uname -m)" = "arm64" ]; then
  if ! /usr/bin/pgrep -q oahd; then
    echo "==> Installing Rosetta 2 (Xerox's rastertospl filter is x86_64-only)"
    softwareupdate --install-rosetta --agree-to-license
  else
    echo "    Rosetta 2 already present."
  fi
fi

# ---- driver files ------------------------------------------------------------
PPD_DEST="$(find_installed_ppd)"
if [ -n "$PPD_DEST" ] && [ -d /Library/Printers/Xerox ] && [ -z "$DMG_ARG" ]; then
  echo "==> Driver already installed ($PPD_DEST) -- skipping package install."
else
  DMG="$DMG_ARG"
  if [ -n "$DMG" ] && ! looks_like_dmg "$DMG"; then
    echo "ERROR: '$DMG' is not a usable DMG file." >&2
    exit 1
  fi

  if [ -z "$DMG" ]; then
    DMG="$(find_local_dmg)"
    [ -n "$DMG" ] && echo "==> Using local driver image: $DMG"
  fi

  if [ -z "$DMG" ]; then
    echo "==> Downloading Xerox Phaser 3020 Mac driver $DRIVER_VERSION"
    TMP="$(mktemp -d)"
    DL="$TMP/Xerox_Phaser_3020_Driver_$DRIVER_VERSION.dmg"
    # Xerox publishes drivers as direct files under download.support.xerox.com;
    # the OS path segment has varied over the years, so try the known layouts.
    for url in \
      "https://download.support.xerox.com/pub/drivers/3020/drivers/macos/ar/Xerox_Phaser_3020_Driver_$DRIVER_VERSION.dmg" \
      "https://download.support.xerox.com/pub/drivers/3020/drivers/macosx/ar/Xerox_Phaser_3020_Driver_$DRIVER_VERSION.dmg" \
      "https://download.support.xerox.com/pub/drivers/3020/drivers/macos12/ar/Xerox_Phaser_3020_Driver_$DRIVER_VERSION.dmg" \
      "https://download.support.xerox.com/pub/drivers/3020/drivers/macos1015/ar/Xerox_Phaser_3020_Driver_$DRIVER_VERSION.dmg" \
    ; do
      echo "    trying $url"
      if curl -fSL --connect-timeout 20 --retry 1 -o "$DL" "$url" 2>/dev/null \
         && looks_like_dmg "$DL"; then
        DMG="$DL"
        break
      fi
      rm -f "$DL"
    done
  fi

  if [ -z "$DMG" ]; then
    cat >&2 <<'EOF'
ERROR: Could not download the driver automatically.

Download "Phaser 3020 Mac Driver" (Xerox_Phaser_3020_Driver_1.06.00.dmg,
8.6 MB) manually from:

    https://www.support.xerox.com/en-us/product/phaser-3020/content/147163

then re-run this script with the file's path:

    bash install.sh ~/Downloads/Xerox_Phaser_3020_Driver_1.06.00.dmg
EOF
    exit 1
  fi

  echo "==> Installing driver package from $DMG"
  MOUNT="$(mktemp -d)/xerox3020"
  mkdir -p "$MOUNT"
  hdiutil attach -nobrowse -readonly -mountpoint "$MOUNT" "$DMG" >/dev/null

  PKG="$(find "$MOUNT" \( -iname '*.pkg' -o -iname '*.mpkg' \) -print 2>/dev/null | head -1 || true)"
  if [ -z "$PKG" ]; then
    echo "ERROR: no installer .pkg found in the DMG. Make sure it is the" >&2
    echo "'Phaser 3020 Mac Driver' (8.6 MB), not the CD software bundle." >&2
    exit 1
  fi

  # The package's Developer ID signature has aged out; -allowUntrusted keeps
  # the (otherwise valid) install working when plain installer refuses it.
  if ! sudo installer -pkg "$PKG" -target /; then
    echo "    installer refused the package signature -- retrying with -allowUntrusted"
    sudo installer -allowUntrusted -pkg "$PKG" -target /
  fi

  hdiutil detach "$MOUNT" -quiet 2>/dev/null || true
  MOUNT=""

  PPD_DEST="$(find_installed_ppd)"
  if [ -z "$PPD_DEST" ]; then
    echo "ERROR: package installed but no Phaser 3020 PPD found in $PPD_DIR" >&2
    exit 1
  fi
fi

echo "==> Clearing Gatekeeper quarantine on filters"
if [ -d /Library/Printers/Xerox ]; then
  sudo xattr -dr com.apple.quarantine /Library/Printers/Xerox 2>/dev/null || true
fi

# ---- print queue -------------------------------------------------------------
if [ -n "$PRINTER_IP" ]; then
  DEVICE_URI="socket://$PRINTER_IP"
else
  echo "==> No PRINTER_IP set -- looking for a USB-connected Phaser 3020"
  DEVICE_URI="$(lpinfo -v 2>/dev/null | awk '{print $2}' \
    | grep -i '^usb://' | grep -i '3020' | head -1 || true)"
  if [ -z "$DEVICE_URI" ]; then
    cat >&2 <<'EOF'
ERROR: no USB Phaser 3020 found and no PRINTER_IP set.

  - USB: plug the printer in, power it on, re-run.
  - Network: re-run as   PRINTER_IP=<printer ip> bash install.sh
    (find the IP in your router's device list, or print the printer's
    configuration report: hold the WPS button ~10 s until it prints).
EOF
    exit 1
  fi
fi

echo "==> (Re)creating CUPS queue '$QUEUE_NAME' -> $DEVICE_URI"
sudo lpadmin -p "$QUEUE_NAME" -E \
  -v "$DEVICE_URI" \
  -P "$PPD_DEST" \
  -D "$QUEUE_DESC" \
  -o printer-is-shared=false
sudo cupsenable "$QUEUE_NAME"
sudo cupsaccept "$QUEUE_NAME"

echo "==> Printing test page"
printf 'Phaser 3020 setup OK %s\n' "$(date)" | lpr -P "$QUEUE_NAME"

echo
echo "Done. Watch the log if the page doesn't come out:"
echo "    tail -f /var/log/cups/error_log"
