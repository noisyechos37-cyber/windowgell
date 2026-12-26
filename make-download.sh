#!/bin/bash
# Puts everything people need into one folder to share. Run after building:
#   bash make-download.sh
# (keep add-to-boot-menu.sh in the same folder as this script)
set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
ISO=$(ls "$HOME"/windowgell-build/windowgell*.iso 2>/dev/null | head -n 1 || true)
[ -f "$ISO" ] || { echo "Build the ISO first."; exit 1; }

OUT="$HOME/windowgell-download"
mkdir -p "$OUT"
cp "$ISO" "$OUT/windowgell.iso"
cp "$HERE/add-to-boot-menu.sh" "$OUT/setup.sh"

cat > "$OUT/README.txt" <<'TXT'
windowgell - how to set it up

Easiest way to try it (Windows, Mac or Linux PC):
  Open windowgell.iso in VirtualBox. Give it 4 GB of memory.
  (Apple Silicon Macs: this ISO is for ordinary 64-bit PCs and won't run well.)

Already using Linux, no USB stick:
  1. Put windowgell.iso and setup.sh in the same folder.
  2. Open a terminal there and type:   bash setup.sh
  3. Restart and pick "windowgell".

If asked to log in:  name family, password live
Back up your files before installing. Don't erase the disk that holds the ISO.
TXT

(cd "$OUT" && sha256sum windowgell.iso setup.sh > SHA256SUMS)
echo "Ready to share: $OUT"
ls -lh "$OUT"
