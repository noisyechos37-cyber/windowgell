#!/bin/bash
# Adds windowgell to this Linux computer's startup menu, so no USB stick is needed.
# It copies the ISO to /windowgell.iso. It does not erase or repartition anything.
#   bash add-to-boot-menu.sh
set -euo pipefail

command -v update-grub >/dev/null || [ -x /usr/sbin/update-grub ] || {
  echo "This computer doesn't have update-grub, so this script can't be used."; exit 1; }

# Look for the ISO next to this script, then in Downloads, then in the build folder
HERE=$(cd "$(dirname "$0")" && pwd)
ISO=${1:-}
if [ -z "$ISO" ]; then
  for f in "$HERE"/windowgell*.iso "$HOME"/Downloads/windowgell*.iso "$HOME"/windowgell-build/windowgell*.iso; do
    if [ -f "$f" ]; then ISO=$f; break; fi
  done
fi
[ -f "$ISO" ] || { echo "windowgell ISO not found. Put it in the same folder as this script."; exit 1; }

sudo cp "$ISO" /windowgell.iso

# Find the kernel files inside the ISO
MNT=$(mktemp -d)
sudo mount -o loop,ro /windowgell.iso "$MNT"
KERNEL=$(cd "$MNT" && ls live/vmlinuz* | head -n 1)
INITRD=$(cd "$MNT" && ls live/initrd* | head -n 1)
sudo umount "$MNT"
rmdir "$MNT"

UUID=$(sudo grub-probe --target=fs_uuid /windowgell.iso)
P=$(sudo grub-mkrelpath /windowgell.iso)

sudo tee /etc/grub.d/41_windowgell >/dev/null <<ENTRY
#!/bin/sh
exec tail -n +3 \$0
menuentry "windowgell" {
  search --no-floppy --fs-uuid --set=root $UUID
  loopback loop $P
  linux (loop)/$KERNEL boot=live components findiso=$P hostname=windowgell username=family
  initrd (loop)/$INITRD
}
ENTRY
sudo chmod 755 /etc/grub.d/41_windowgell
sudo update-grub

echo "Done. Restart and pick 'windowgell' in the startup menu (hold Shift or tap Esc if it's hidden)."
echo "To undo:  sudo rm /etc/grub.d/41_windowgell /windowgell.iso && sudo update-grub"
